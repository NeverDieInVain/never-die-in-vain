extends SceneTree
## A MOD'S OWN PILOT CLIPS (scripts/set4_pilot.gd _own_clip): UAL1_Female.glb plays on the women as it was made, the men and every
## clip it hasn't stay the game's. The file is made here, in the pack's own scene: nothing is written.
##   godot --headless --audio-driver Dummy --path . -s tools/own_clips_test.gd
## Prints OWN CLIPS lines and PASS or FAIL last; exit 1 on a failure.

const FEMALE := "res://assets/quaternius/ual/UAL1_Female.glb"
const WOMAN := "res://assets/pilots/set4/master_bob.glb"
const MAN := "res://assets/pilots/set4/m_crewcut.glb"
const TURN := Quaternion(0.0, 0.0, 0.17364818, 0.98480775)  # (20 degrees: what the file's clips differ by)
var S4: GDScript
var bad := 0
var n := 0


func _initialize() -> void:
	_run.call_deferred()


func _ok(good: bool, what: String) -> void:
	n += 1
	if not good:
		bad += 1
		print("OWN CLIPS FAIL: ", what)


func _run() -> void:
	S4 = load("res://scripts/set4_pilot.gd")
	var was_w := _clips(WOMAN)
	var was_m := _clips(MAN)
	_ok(was_w.size() == 7 and not was_w.has("sprint"), "without a file: %s" % [was_w.keys()])
	# a file with four clips: Idle, Sprint, Sitting_Idle, and Interact, which only pack_clip asks for
	var made := _file(["Idle", "Sprint", "Sitting_Idle", "Interact"])
	var now_w := _clips(WOMAN)
	var now_m := _clips(MAN)
	for c in ["idle", "sprint", "sitting_idle", "x/interact"]:
		var src: Animation = made[c.trim_prefix("x/")]
		_ok(now_w.has(c) and is_equal_approx(now_w[c].length, src.length), c + ": not the file's length")
		for b in ["spine_02", "Head", "clavicle_l", "thigh_l", "upperarm_r"]:
			_ok(now_w.has(c) and _same(now_w[c], src, b), "%s: %s isn't as made" % [c, b])
	_ok(not _same(was_w["idle"], made["idle"], "Head"), "the check can't tell the game's idle from the file's")
	_ok(_same(now_w["sitting_talking"], made["sitting_idle"], "spine_02"), "her own seat, but the game's when spoken to")
	for c in ["walk", "jog_fwd", "idle_talking"]:
		_ok(_same(now_w[c], was_w[c], "spine_02") and _same(now_w[c], was_w[c], "Head"), c + ": not in the file, yet changed")
	_ok(now_m.keys() == was_m.keys(), "the men's clips: %s" % [now_m.keys()])
	for c in was_m:
		_ok(_same(now_m[c], was_m[c], "spine_02") and is_equal_approx(now_m[c].length, was_m[c].length), "the men's %s changed" % c)
	# the sprint: the file's for her, the game's for him
	var dances: GDScript = load("res://scripts/lobby_dance.gd")
	for who in [[WOMAN, "sprint", ""], [MAN, "jog_fwd", dances.SPRINT]]:
		var c = load("res://scripts/chibi.gd").new()
		c.setup({"set4": who[0], "body": "female" if who[0] == WOMAN else "male"})
		root.add_child(c)
		c.move = dances.SPRINT_MOVE
		c._process(0.02)
		_ok(c._s4.ap.assigned_animation == who[1] and c._s4.dance == who[2], "%s sprints on %s / %s" % [who[0].get_file(), c._s4.ap.assigned_animation, c._s4.dance])
		c.free()
	# the fingers: as made in a file on her own hand, left out in one on the mannequin's (it would shear her mitten)
	_ok(not _keys(now_w["idle"], "index_01_r"), "the mannequin's fingers on a mitten")
	made = _file(["Idle"], WOMAN)
	_ok(_same(_clips(WOMAN)["idle"], made["idle"], "index_01_r"), "a file on her own hand: its fingers aren't as made")
	# a file that can't be read, and one with no skeleton: left out
	_put(Resource.new())
	_ok(_same(_clips(WOMAN)["idle"], was_w["idle"], "Head"), "a file that can't be read: not the game's idle")
	var empty := Node3D.new()
	var ps := PackedScene.new()
	ps.pack(empty)
	empty.free()
	_put(ps)
	_ok(_same(_clips(WOMAN)["idle"], was_w["idle"], "Head"), "a file with no skeleton: not the game's idle")
	print("OWN CLIPS %s: %d checks, %d bad" % ["FAIL" if bad else "PASS", n, bad])
	quit(1 if bad else 0)


## Her clips by name: the state's, and one IsoLife would ask for.
func _clips(path: String) -> Dictionary:
	S4._libs.clear()
	S4._xlibs.clear()
	var p = S4.new()
	root.add_child(p)
	p.build(path)
	p.pack_clip("Interact")
	var out := {}
	for c in p.ap.get_animation_list():
		out[String(c)] = p.ap.get_animation(c)
	p.free()
	return out


## The women's file: these clips of the pack, every bone's keys turned; [clip, lower case: its Animation]. hand: with this
## model's fingers at rest, not the mannequin's.
func _file(names: Array, hand := "") -> Dictionary:
	var scene: Node = (load(S4.WALK_LIB) as PackedScene).instantiate()
	if hand != "":
		var body: Node = (load(hand) as PackedScene).instantiate()
		var from := body.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		var to := scene.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		for b in to.get_bone_count():
			if S4.FINGERS.any(func(f): return to.get_bone_name(b).begins_with(f)):
				to.set_bone_rest(b, from.get_bone_rest(from.find_bone(to.get_bone_name(b))))
		body.free()
	var sap := scene.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var out := {}
	var lib := AnimationLibrary.new()
	for c: String in names:
		var a := S4._clip_of([sap], c) as Animation
		for t in a.get_track_count():
			if a.track_get_type(t) == Animation.TYPE_ROTATION_3D:
				for k in a.track_get_key_count(t):
					a.track_set_key_value(t, k, (a.track_get_key_value(t, k) as Quaternion) * TURN)
		lib.add_animation(c, a)
		out[c.to_lower()] = a
	for l in sap.get_animation_library_list():
		sap.remove_animation_library(l)
	sap.add_animation_library("", lib)
	var ps := PackedScene.new()
	ps.pack(scene)
	scene.free()
	_put(ps)
	return out


func _put(file: Resource) -> void:
	file.take_over_path(FEMALE)
	set_meta("file", file)  # (held: the cache doesn't)
	if S4._srcs.has(FEMALE):
		if S4._srcs[FEMALE][2] != null:
			(S4._srcs[FEMALE][2] as Node).free()
		S4._srcs.erase(FEMALE)


func _keys(a: Animation, bone: String) -> bool:
	return range(a.get_track_count()).any(func(t): return String(a.track_get_path(t)).get_slice(":", 1) == bone)


func _same(a: Animation, b: Animation, bone: String) -> bool:
	var q := []
	for x in [a, b]:
		for t in x.get_track_count():
			if x.track_get_type(t) == Animation.TYPE_ROTATION_3D and String(x.track_get_path(t)).get_slice(":", 1) == bone:
				q.append(x.rotation_track_interpolate(t, 0.0))
				q.append(x.rotation_track_interpolate(t, x.length * 0.4))
				break
	return q.size() == 4 and q[0].is_equal_approx(q[2]) and q[1].is_equal_approx(q[3])
