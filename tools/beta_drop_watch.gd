extends Node
## (tools/beta_drop_test.gd starts it) BETA THAT FALL and BETA THAT ARE MOVED (0.7.12, scripts/beta_drop.gd): files with bad values refused with a reason, then the example
## (tools/mission_kit/op_examples/ashfall-from-above.json) flown on the autopilot, watching the formations tick by tick. Headless.
##   godot --headless --fixed-fps 60 --audio-driver Dummy --path . -s tools/beta_drop_test.gd -- --no-mods --op-watch --op-file=tools/mission_kit/op_examples/ashfall-from-above.json
const FILE := "res://tools/mission_kit/op_examples/ashfall-from-above.json"
var bad := 0


func _ready() -> void:
	_run.call_deferred()


func ok(yes: bool, what: String) -> void:
	print("%s  %s" % ["PASS" if yes else "FAIL", what])
	if not yes:
		bad += 1


func refused(Ops, base: Dictionary, what: String, change: Callable, says: String) -> void:
	var d: Dictionary = base.duplicate(true)
	change.call(d["changes"])
	var e := String(Ops.check(d))
	ok(e.contains(says), "%s: %s" % [what, e if e != "" else "(accepted)"])


func _run() -> void:
	var Ops = load("res://scripts/custom_missions/variant.gd")
	var base: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	ok(String(Ops.check(base)) == "", "the example flies: %s" % Ops.check(base))
	refused(Ops, base, "height as text", func(c): c["place"]["add"]["first_fall"]["height"] = "high", "20 to 2000")
	refused(Ops, base, "height 9000", func(c): c["place"]["add"]["first_fall"]["height"] = 9000, "20 to 2000")
	refused(Ops, base, "height on tanks", func(c): c["place"]["add"]["t"] = {"kind": "ally", "type": "mbt", "at": [0, 0], "height": 300}, "has no \"height\"")
	refused(Ops, base, "teleport with no place", func(c): c["events"][1]["do"] = [["teleport", "op_ambush"]], "needs 1 more")
	refused(Ops, base, "teleport's place as text", func(c): c["events"][1]["do"] = [["teleport", "op_ambush", "north"]], "[x, z]")
	refused(Ops, base, "teleport off the map", func(c): c["events"][1]["do"] = [["teleport", "op_ambush", [90000, 0]]], "13000")
	refused(Ops, base, "teleport's place a number", func(c): c["events"][1]["do"] = [["teleport", "op_ambush", 5]], "[x, z]")
	refused(Ops, base, "teleport's height -5", func(c): c["events"][1]["do"] = [["teleport", "op_ambush", [0, 0], -5]], "20 to 2000")
	refused(Ops, base, "teleport a herd that isn't there", func(c): c["events"][1]["do"] = [["teleport", "op_nobody", [0, 0]]], "op_nobody")
	refused(Ops, base, "teleport a number", func(c): c["events"][1]["do"] = [["teleport", 7, [0, 0]]], "takes text")
	var Audit = load("res://scripts/custom_missions/op_audit.gd")
	var d2: Dictionary = base.duplicate(true)
	d2["changes"]["place"]["add"]["first_fall"]["height"] = 9000
	d2["changes"]["events"][1]["do"] = [["teleport", "op_ambosh", [90000, 0], 5]]
	print("AUDIT ", JSON.stringify(Audit.audit(d2)))
	get_tree().change_scene_to_file("res://main.tscn")
	await get_tree().scene_changed
	await _fly()
	print("BETADROP TEST: %s" % ("PASS" if bad == 0 else "FAIL (%d)" % bad))
	get_tree().quit(1 if bad > 0 else 0)


## The formation of a placed group.
func blob(g: String) -> Dictionary:
	var m = get_tree().current_scene
	return m.swarm.nest_blobs(int(m.story.groups[g]))[0]


func at(b: Dictionary) -> Vector2:
	return Vector2(b["pos"].x, b["pos"].z)


## How high its meshes are drawn (the shader's lift), 0 with their own materials.
func up(b: Dictionary) -> float:
	var hi := 0.0
	for ch in b["chunks"].values():
		for mi in ch["mi"]:
			var v = (mi.material_override as ShaderMaterial).get_shader_parameter("g_lift")
			hi = maxf(hi, float(v) if v != null else 0.0)
	return hi


func out(b: Dictionary) -> int:
	return (b["creatures"] as Array).filter(func(c): return Swarm.balive(c) and Swarm.bdet(c)).size()


func alive(b: Dictionary) -> int:
	return (b["creatures"] as Array).filter(func(c): return Swarm.balive(c)).size()


## One fall watched from start to end: the highest it was drawn, for how long, and whether it was ever off its rule up there.
func fall(what: String, b: Dictionary, h: float, where: Vector2, limit: float) -> void:
	var m = get_tree().current_scene
	var t0: float = m.mission_t
	while not (b.has("drop") and BetaDrop.live._fall.has(m.swarm.blobs.find(b))) and m.mission_t - t0 < limit:
		await get_tree().physics_frame
	var t1: float = m.mission_t
	var n := alive(b)
	var top := up(b)
	var last := top
	var odd := ""
	while b.has("drop") and m.mission_t - t1 < 60.0:
		await get_tree().process_frame
		if not b.has("drop"):
			break
		var y := up(b)
		if y > last + 0.01:
			odd = "it rose"
		if last - y > BetaDrop.V_MAX * 0.2:
			odd = "it snapped down %.0f m" % (last - y)
		last = y
		if not b.get("asleep", false) or out(b) > 0 or not b["node"].visible:
			odd = "asleep %s, %d broken off, drawn %s" % [b.get("asleep", false), out(b), b["node"].visible]
	ok(top > h * 0.95 and odd == "", "%s falls: drawn %.0f m up at %.1f, down %.1f s later (last seen %.1f m up)%s" % [what, top, t1, m.mission_t - t1, last, "; " + odd if odd != "" else ""])
	ok(at(b).distance_to(where) < 40.0 and up(b) == 0.0 and absf(b["node"].position.y) < 0.01 and not b.get("asleep", false), "%s is on the ground at (%.0f, %.0f), awake, on its own materials" % [what, at(b).x, at(b).y])
	ok(alive(b) == n, "%s: %d alive before, %d after" % [what, n, alive(b)])
	var inside := 0
	for c in b["creatures"]:
		var q := at(b) + Vector2(Swarm.boff(c).x, Swarm.boff(c).z)
		if Swarm.balive(c) and Game.props.roof_at(q.x, q.y, 1.0e4) != -INF:
			inside += 1
	ok(inside == 0, "%s: %d in a building" % [what, inside])


## It fights: some of it broken off on somebody within `limit` s.
func fights(what: String, b: Dictionary, limit: float) -> void:
	var m = get_tree().current_scene
	var t0: float = m.mission_t
	while out(b) < 5 and m.mission_t - t0 < limit:
		await get_tree().physics_frame
	ok(out(b) >= 5, "%s attacks: %d of it broken off %.1f s after" % [what, out(b), m.mission_t - t0])


func _fly() -> void:
	var m = get_tree().current_scene
	while m.get("story") == null or m.story == null or BetaDrop.live == null:
		await get_tree().physics_frame
	var a := blob("op_first_fall")
	ok(a.get("asleep", false) and not a["node"].visible and not a.has("wake_r"), "first_fall waits out of sight before the fight")
	var amb := blob("op_ambush")
	ok(amb.has("wake_r") and not amb.has("drop"), "ambush (no height) is an ordinary sleeping herd")
	fall("ridge_lasers", blob("op_ridge_lasers"), 400.0, Vector2(1500, -1500), 20.0)
	jump(amb)
	late(blob("op_late_fall"))
	await fall("first_fall", a, 600.0, Vector2(0, -900), 20.0)
	await fights("first_fall", a, 25.0)
	await fall("first_fall again (moved by an event)", a, 500.0, Vector2(0, 1200), 60.0)
	await fights("first_fall again", a, 60.0)
	while _busy > 0 and m.mission_t < 300.0:
		await get_tree().physics_frame
	ok(_busy == 0 and not BetaDrop.live.is_processing(), "nothing runs once nothing's in the air")


var _busy := 0


func jump(b: Dictionary) -> void:
	_busy += 1
	var m = get_tree().current_scene
	var was := at(b)
	while at(b) == was and m.mission_t < 120.0:
		await get_tree().physics_frame
	ok(at(b).distance_to(Vector2(-700, 500)) < 5.0 and alive(b) == 300, "ambush is at (%.0f, %.0f) at %.1f, on the ground (drawn %.0f m up), %d alive" % [at(b).x, at(b).y, m.mission_t, up(b), alive(b)])
	await fights("ambush", b, 60.0)
	_busy -= 1


func late(b: Dictionary) -> void:
	_busy += 1
	await fall("late_fall (a reserve, on an event)", b, 900.0, Vector2(900, 300), 120.0)
	await fights("late_fall", b, 150.0)  # (the director walks it to the flight, 1.5 km off)
	_busy -= 1
