extends SceneTree
## PILOT MOTION (scripts/set4_motion.gd, data/pilot_motion.json): the file holds the game's own numbers; a mod's patch sets the
## blend, the start, the speed and the limits by clip and by pair, measured on a pilot; a wrong value is left out and named.
##   godot --headless --audio-driver Dummy --path . -s tools/pilot_motion_test.gd
## Prints PILOT MOTION lines and PASS or FAIL last; exit 1 on a failure.

const PATH := "res://data/pilot_motion.json"
const DT := 1.0 / 60.0
var M: GDScript
var S4: GDScript
var mods: Node
var bad := 0
var n := 0


func _initialize() -> void:
	_run.call_deferred()


func _ok(good: bool, what: String) -> void:
	n += 1
	if not good:
		bad += 1
		print("PILOT MOTION FAIL: ", what)


func _run() -> void:
	mods = root.get_node("Mods")
	M = load("res://scripts/set4_motion.gd")
	S4 = load("res://scripts/set4_pilot.gd")
	var dances: GDScript = load("res://scripts/dance_clip.gd")
	dances._clips["sprint"] = _sprint(0.6, 0.3)  # (Mixamo's isn't in the public repo)
	_patch(null)
	_ok(M._clips == M.GAME, "the file isn't the game's own numbers: %s" % [M._clips])

	# the nearest row that has the value: the pair, the clip, "*" from it, "*"
	_patch({"*": {"blend": 0.4, "from": {"Walk": {"blend": 0.5, "speed": 2}}}, "walk": {"blend": 0.6, "from": {"Jog_Fwd": {"blend": 0.7}}}, "ual2/Idle_FoldArms": {"blend": 1}})
	for c in [["idle", "idle_talking", 0.4], ["idle", "walk", 0.5], ["walk", "idle", 0.6], ["walk", "jog_fwd", 0.7], ["ual2_idle_foldarms", "walk", 1.0], ["sprint", "walk", 0.12], ["jog_fwd", "sprint", 0.25]]:
		_ok(is_equal_approx(M.num(c[0], c[1], "blend"), c[2]), "%s from %s blends %s, not %s" % [c[0], c[1], M.num(c[0], c[1], "blend"), c[2]])
	_ok(M.num("idle", "walk", "speed") == 2.0 and M.num("walk", "idle", "speed") == 1.0, "the speed by row")

	# on a pilot: how long the blend lasts, how fast the clip plays, where it starts
	for s in [0.0, 0.2, 0.6]:
		_patch({"Walk": {"blend": s}})
		_ok(absf(_blend_time() - s) < 0.04, "a blend of %s s took %.2f" % [s, _blend_time()])
	_patch({"Idle": {"speed": 0.5}, "Walk": {"start": 0.25, "speed": 1.5, "blend": 0}})
	var p = _pilot()
	var idle: float = p.ap.current_animation_position
	_go(p, 0.0, 12)
	_ok(absf(fposmod(p.ap.current_animation_position - idle, p.ap.current_animation_length) - 0.1) < 0.01, "the idle she's built with isn't at its speed")
	_go(p, 0.55, 1)
	var len: float = p.ap.get_animation("walk").length
	_ok(absf(p.ap.current_animation_position - (len * 0.25 + DT * 1.5)) < 0.002, "a walk from 0.25 of it at 1.5x is at %s of %s" % [p.ap.current_animation_position, len])
	p.drive(0.0, true)
	_ok(p.ap.assigned_animation == "sitting_idle" and p.ap.current_animation_position == 0.0, "a chair")
	p.free()

	# the limits, for her clips and for the sprint laid over them
	_patch({"Walk": {"above": 0.3}, "Jog_Fwd": {"above": 0.5}, "Sprint": {"above": 2}})
	var c = load("res://scripts/chibi.gd").new()
	c.setup({"set4": "res://assets/pilots/set4/master_bob.glb", "body": "female"})
	root.add_child(c)
	for m in [[0.2, "idle"], [0.4, "walk"], [0.55, "jog_fwd"], [1.3, "jog_fwd"]]:
		c.move = m[0]
		c._process(DT)
		_ok(c._s4.ap.assigned_animation == m[1] and c._s4.dance == "", "at %s she's on %s" % [m[0], c._s4.ap.assigned_animation])
	_patch(null)
	c._process(DT)
	_ok(c._s4.dance == "sprint", "the game's own limit for the sprint")
	c.free()

	# out of the sprint laid over her, the jog that was on under it too: the pair's values are the sprint's
	for to in [[0.0, "Idle"], [0.55, "Walk"], [1.0, "Jog_Fwd"]]:
		_patch({to[1]: {"from": {"Sprint": {"start": 0.5, "speed": 2}, "Jog_Fwd": {"start": 0.1, "speed": 3}}}})
		p = _pilot()
		for from in [0.0, 1.0]:  # (into the sprint from standing, and from the jog)
			_go(p, from, 30)
			_go(p, 1.3, 30)
			_go(p, to[0], 1)
			len = p.ap.current_animation_length
			_ok(p.ap.assigned_animation == to[1].to_lower() and p.ap.get_playing_speed() == 2.0 and absf(p.ap.current_animation_position - len * 0.5) < DT * 2.1, "%s from the sprint: %s at %.2f of %.2f, %sx" % [to[1], p.ap.assigned_animation, p.ap.current_animation_position, len, p.ap.get_playing_speed()])
			_go(p, to[0], 3)
			_ok(p.ap.current_animation_position > len * 0.5 + DT * 5.0, "%s from the sprint doesn't go on" % to[1])
		p.free()
	_patch(null)
	p = _pilot()
	_go(p, 1.0, 17)
	var jog: float = p.ap.current_animation_position
	_go(p, 1.3, 30)
	_go(p, 1.0, 1)
	_ok(absf(p.ap.current_animation_position - jog) < DT * 1.1, "the game's own: the jog goes on from %.3f after the sprint, not %.3f" % [jog, p.ap.current_animation_position])
	p.free()

	# nothing of the jog under it shows once the sprint has let go, however long the other blends are
	for row in [[{"*": {"blend": 2}}, 0.25], [{"*": {"blend": 2, "from": {"Sprint": {"blend": 0.1}}}}, 0.1], [{"Walk": {"from": {"Sprint": {"blend": 0}, "Jog_Fwd": {"blend": 3}}}}, 0.0]]:
		for from in [[0.0, 150], [0.55, 150], [1.0, 150], [0.55, 12], [1.0, 12]]:  # (and into the sprint while the blend before it lasts)
			for to in [[0.55, "walk"], [0.0, "idle"], [1.0, "jog_fwd"]]:
				_patch(row[0])
				p = _pilot()
				_go(p, from[0], from[1])
				_go(p, 1.3, 30)
				var out: float = M.num(to[1], "sprint", "blend")
				_go(p, to[0], ceili(out / DT) + 3)
				_ok(_off(p, to[1]) < 0.02, "%s: from %s by the sprint to %s she's still %.2f off it, %.2f s after" % [row[0], from, to[1], _off(p, to[1]), out])
				p.free()

	# the sprint again before a mod's longer way out of it is over: on from the pose she's in
	_patch({"*": {"from": {"Sprint": {"blend": 0.5}}}})
	for to in [0.0, 0.55]:
		for gap in [1, 5, 10, 20]:
			p = _pilot()
			_go(p, 0.0, 45)
			_go(p, 1.3, 45)
			_go(p, to, gap)
			var was: Array = p._pose()
			_go(p, 1.3, 1)
			_ok(_turn(was, p._pose()) < 30.0, "a joint turns %.0f degrees as she sprints again after %d frames at %s" % [_turn(was, p._pose()), gap, to])
			p.free()

	# a routine's clip is for standing: whatever the limits, never while she crosses the room
	_patch({"Walk": {"above": 0.8}})
	p = _pilot()
	p.play_clip("Interact")
	_ok(p.clip != "", "no Interact")
	for m in [[0.3, true], [0.7, false], [1.0, false]]:
		_go(p, m[0], 2)
		_ok((p.ap.assigned_animation == p.clip) == m[1], "a routine's clip at %s: %s" % [m[0], p.ap.assigned_animation])
	p.free()

	# a skeleton of a mod's without the game's leg bones has no step to go on from
	_patch({"Walk": {"start": "step"}, "Jog_Fwd": {"start": "step"}})
	p = _pilot()
	for a in ["walk", "jog_fwd"]:
		p.ap.get_animation(a).remove_meta("stride")
	p._sk.set_bone_name(p._sk.find_bone("calf_l"), "shin")
	_ok(M._stride(p, "walk") == {} and M._stride(p, "jog_fwd") == {}, "a step without a calf")
	for a in ["walk", "jog_fwd"]:
		p.ap.get_animation(a).remove_meta("stride")
	p.free()

	# "step": the legs go on from where they were, at 16 points of the step; from the first frame they don't
	var worst := {}
	p = _pilot()
	for start in ["step", 0]:
		_patch({"*": {"start": start, "blend": 0}, "Sprint": {"blend": 0}})
		for pair in [[0.55, 1.0], [1.0, 0.55], [0.55, 1.3], [1.3, 0.55], [1.0, 1.3], [1.3, 1.0]]:
			for i in 16:
				worst[start] = maxf(worst.get(start, 0.0), _jump(p, pair[0], pair[1], i))
	# (not 0: the step goes by the thighs, and each clip bends its knees its own way)
	_ok(worst["step"] < 0.4 and worst[0] > 0.9, "the legs jump %.2f of a step in step, %.2f from the first frame" % [worst["step"], worst[0]])
	print("PILOT MOTION the legs' jump at a change of clip, of half a pair of steps: %.2f in step, %.2f from the first frame" % [worst["step"], worst[0]])
	_smooth()
	p.free()
	_patch({"Walk": {"start": "step", "blend": 0}})
	p = _pilot()
	_go(p, 0.0, 30)
	_go(p, 0.55, 1)
	_ok(p.ap.current_animation_position < DT * 1.1, "from standing there's no step: the first frame")
	p.free()

	_wrong()
	_patch(null)
	print("PILOT MOTION %s: %d checks, %d bad" % ["FAIL" if bad else "PASS", n, bad])
	quit(1 if bad else 0)


## No joint snaps at a change of clip, wherever the new one starts: in the frame of the change it turns no more than in a
## frame of the clips themselves and of the blend between them.
func _smooth() -> void:
	var most := 0.0
	var rows := [0, 0.5, "step"].map(func(s): return {"Walk": {"start": s}, "Jog_Fwd": {"start": s}, "Sprint": {"start": s}, "Idle": {"start": 0.5}})
	rows += [{"Jog_Fwd": {"blend": 0}, "Sprint": {"blend": 0.25}}, {"Jog_Fwd": {"from": {"Sprint": {"blend": 0}}}}]  # (the jog under the sprint at once: it doesn't show)
	for row: Dictionary in rows:
		_patch(row)
		for pair in [[0.0, 0.55], [0.55, 0.0], [0.55, 1.0], [1.0, 0.55], [0.0, 1.3], [1.3, 0.0], [0.55, 1.3], [1.3, 0.55], [1.0, 1.3], [1.3, 1.0]]:
			if M.num("walk" if pair[1] == 0.55 else "idle" if pair[1] == 0.0 else "sprint" if pair[1] > 1.2 else "jog_fwd", "sprint" if pair[0] > 1.2 else "", "blend") == 0.0:
				continue  # (at once, as asked)
			for i in 4:
				var p = _pilot()
				_go(p, pair[0], 40 + i * 7)
				var was: Array = p._pose()
				var turn := 0.0
				for f in 2:
					_go(p, pair[1], 1)
					var now: Array = p._pose()
					turn = maxf(turn, _turn(was, now))
					was = now
				most = maxf(most, turn)
				_ok(turn < 30.0, "a joint turns %.0f degrees in a frame from %s to %s, %s" % [turn, pair[0], pair[1], row])
				p.free()
	print("PILOT MOTION the most a joint turns in the first two frames of a change: %.0f degrees" % most)


## Every value of every kind in every place: each that isn't right is named, and what's left is usable.
func _wrong() -> void:
	var junk := [null, true, "x", "", "step", [], [1], {}, {"x": 1}, -5, 1e9, 1e999, 0.5]
	for k in ["blend", "start", "speed", "above", "from", "nope"]:
		for v in junk:
			for clip in ["*", "Walk", "Idle", "ual2/Idle_Rail", "Nobody"]:
				for d in [{clip: {k: v}}, {"Idle": {"from": {clip: {k: v}}}}, {clip: v}]:
					_patch(d)
					for r: Dictionary in M._clips.values():
						_sound(r, d)
	for whole in [[], 5, {"clips": []}, {"clips": 5}, {"clip": {}}, "x"]:
		_patch(null, whole)
		_ok(M._clips == M.GAME and _said() == 1, "%s: %d said" % [whole, _said()])
	for d in [[{"Wlak": {"blend": 1}}, "Wlak"], [{"Walk": {"blend": "slow"}}, "must be a number"], [{"Walk": {"from": {"Nope": {}}}}, "Nope"], [{"Idle": {"start": "step"}}, "is for Walk"],
			[{"Walk": {"blend": 30}}, "30 -> 3.0"], [{"Walk": {"from": ["Idle"]}}, "must be an object"], [{"Idle": {"above": 1}}, "isn't one the game knows here"], [{"Walk": {"from": {"*": {}}}}, "no clip is called"],
			[{"Walk": {"from": {"": {"blend": 1}}}}, "no clip is called"], [{"": {"blend": 1}}, "no clip is called"]]:
		_patch(d[0])
		_ok(_said() == 1 and d[1] in mods.problems["motion_test"][0], "%s: said %s" % [d[0], mods.problems])
		_ok(M._clips["walk"].get("blend", 0.2) != 1.0, "%s counts for every walk" % [d[0]])
	_patch({"Walk": {"_note": "mine", "blend": 0.3, "from": {"_why": "x"}}, "_why": "x"})
	_ok(_said() == 0 and is_equal_approx(M.num("walk", "", "blend"), 0.3), "a \"_\" key is a comment: %s" % [mods.problems])


func _sound(r: Dictionary, d) -> void:
	for k in r:
		if k == "from":
			for f in r[k]:
				_sound(r[k][f], d)
		elif not ((r[k] is float and r[k] >= M.RANGE[k][0] and r[k] <= M.RANGE[k][1]) or (k == "start" and r[k] is String and r[k] == "step")):
			_ok(false, "%s left %s: %s in the table" % [d, k, r[k]])
			return
	_ok(true, "")


func _said() -> int:
	return (mods.problems.get("motion_test", []) as Array).size()


## The table read again with a mod's patch on its "clips"; whole: on the file itself.
func _patch(clips, whole = null) -> void:
	mods.patches.erase(PATH)
	mods._merged.clear()
	mods.problems.clear()
	if clips != null or whole != null:
		mods.patches[PATH] = [{"mod": "motion_test", "file": "patches/motion_test/data/pilot_motion.json", "data": whole if whole != null else {"clips": clips}, "md5": ""}]
		if mods.active.is_empty():
			mods.active.append({"id": "motion_test", "file": ""})
	M._clips.clear()
	M._load()


func _pilot():
	var p = S4.new()
	root.add_child(p)
	p.build("res://assets/pilots/set4/master_bob.glb")
	p.set_process(false)
	for a: AnimationPlayer in [p.ap, p.ap_up, p.ap_grip]:
		a.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	p.drive(0.0, false)
	return p


func _go(p, move: float, frames: int) -> void:
	for i in frames:
		p.dance = "sprint" if move > M.above("sprint") else ""
		p.drive(move, false)
		if p.ap.active:
			p.ap.advance(DT)
		p._process(DT)


## The most a joint turns from one pose to the next (degrees).
func _turn(was: Array, now: Array) -> float:
	return range(now.size()).map(func(b): return rad_to_deg((was[b][1] as Quaternion).angle_to(now[b][1]))).max()


## How far her arms and thighs are from where this clip alone has them now (radians).
func _off(p, clip: String) -> float:
	var a: Animation = p.ap.get_animation(clip)
	var most := 0.0
	for bone in ["upperarm_l", "upperarm_r", "thigh_l", "thigh_r"]:
		var t := a.find_track(NodePath("%s:%s" % [p.model.get_path_to(p._sk), bone]), Animation.TYPE_ROTATION_3D)
		most = maxf(most, a.rotation_track_interpolate(t, p.ap.current_animation_position).angle_to(p._sk.get_bone_pose_rotation(p._sk.find_bone(bone))))
	return most


## How long a walk takes to be only the walk, from standing.
func _blend_time() -> float:
	var p = _pilot()
	_go(p, 0.0, 20)
	var a: Animation = p.ap.get_animation("walk")
	var b: int = p._sk.find_bone("upperarm_l")
	var t := a.find_track(NodePath("%s:upperarm_l" % p.model.get_path_to(p._sk)), Animation.TYPE_ROTATION_3D)
	var last := 0
	for i in 60:
		_go(p, 0.55, 1)
		if a.rotation_track_interpolate(t, p.ap.current_animation_position).angle_to(p._sk.get_bone_pose_rotation(b)) > 0.006:
			last = i + 1
	p.free()
	return last * DT


## How far the legs jump as she goes from one speed to another, at i of 16 points of the step: in parts of half a pair of steps
## (1: the other leg is ahead), by where each clip's feet are in their own loop.
func _jump(p, from: float, to: float, i: int) -> float:
	_go(p, from, 40 + i * 3)
	var was := _lead(p)
	_go(p, to, 1)
	if to < 1.2 and from > 1.2:
		_go(p, to, 1)  # (the sprint laid over her is let go a frame later)
	var now := _lead(p)
	return absf(wrapf(now - was, -0.5, 0.5)) * 2.0


## Where in a pair of steps the feet are (0 to 1, 0 the left furthest ahead): her feet now, and where the same clip has them furthest.
func _lead(p) -> float:
	var on: String = p._seen
	var at: float = p._seen_at
	var laid: bool = p._dance_on == "sprint"
	var length: float = load("res://scripts/dance_clip.gd").length("sprint") if laid else p.ap.get_animation(on).length
	var best := -INF
	var peak := 0.0
	for k in 60:
		if laid:
			load("res://scripts/dance_clip.gd").apply_figure(p._sk, p._dance_rig, load("res://scripts/dance_clip.gd").sample("sprint", length * k / 60.0))
		else:
			_pose(p, p.ap.get_animation(on), length * k / 60.0)
		var d := _feet(p)
		if d > best:
			best = d
			peak = k / 60.0
	return fposmod(at / length - peak, 1.0)


func _pose(p, a: Animation, t: float) -> void:
	for i in a.get_track_count():
		var b: int = p._sk.find_bone(String(a.track_get_path(i)).get_slice(":", 1))
		if a.track_get_type(i) == Animation.TYPE_ROTATION_3D:
			p._sk.set_bone_pose_rotation(b, a.rotation_track_interpolate(i, t))


func _feet(p) -> float:
	var ahead: Vector3 = (p._chain(p._sk).basis.inverse() * Vector3.BACK).normalized()
	return (p._sk.get_bone_global_pose(p._sk.find_bone("foot_l")).origin - p._sk.get_bone_global_pose(p._sk.find_bone("foot_r")).origin).dot(ahead)


## A sprint to lay over her, as DanceClip reads one: the left thigh furthest forward at `lead` of the loop.
func _sprint(length: float, lead: float) -> Dictionary:
	var ks := []
	for i in 19:
		var q := {}
		for r: String in load("res://scripts/dance_clip.gd").ROLES:
			var leg := 0.9 if r.begins_with("thigh") or r.begins_with("shin") or r.begins_with("foot") else 0.0
			var lag := 0.0 if r.begins_with("thigh") else 0.11  # (the knee bends, as a Mixamo sprint's: the shin is furthest forward after its thigh)
			var t := Quaternion(Vector3.RIGHT, leg * cos(TAU * (i / 18.0 - lead - lag)) * (1.0 if r.ends_with("_l") else -1.0))
			q[r] = [t.x, t.y, t.z, t.w]
		ks.append({"q": q, "h": [0.0, 0.0, -3.0 * i / 18.0], "a": 0.02})
	return {"length": length, "fps": 18.0 / length, "keys": ks}
