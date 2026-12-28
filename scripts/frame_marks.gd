extends Node
## WHICH NODE A FREEZE STOPPED IN, past the HUD (Sentry NDIV-5Y, 2026-12-24: a mission stopped for good in "game scripts,
## main.gd past its "hud" part", and some thirty nodes run after the HUD's). main.gd's own parts are named by Crash.note_step
## and note_past; for what runs after them, a mark goes in just before each node with a script: a node whose _process is two
## writes (Crash's step, already an index), so the watchdog's "Stopped in" names the script. A mark covers its node and the
## nodes under it. Nodes with a process_priority run later, apart from their neighbours: their marks carry the same
## priority, and one more behind each, so whatever runs next isn't taken for it.
## Marked: what comes after the HUD in main.gd's children and in the HUD's layer, the HUD's own children and the story's,
## and any added later (a mod's too). Not marked: what runs before the HUD, and the physics half of the frame.
## Nothing is built or looked up a frame: names and marks are made when a node is.
##
## THE BASE TOO (base(), NDIV-4Y: the base stopped in "game scripts" and nothing more, on several PCs): the lobby's own
## frame, each node with a script in it, and those in its plain containers (its layers), panels opened later among them.
##
## Test: --crashtest-freeze-in=<script>[:<s>] stops the main thread for good inside that node's part of the frame, s (3)
## seconds after the mission has loaded; the next launch's report should say "Stopped in: game scripts, <script> ...".


class Mark extends Node:
	var id := 0

	func _process(_dt: float) -> void:
		Crash._step_past = false
		Crash._step = id


## (the test) Under the node to stop in: never comes back.
class Stop extends Node:
	var left := 3.0

	func _process(dt: float) -> void:
		left -= dt
		if left <= 0.0:
			LogBatch.out("TEST freeze: the main thread stops here for good, under %s" % get_parent().get_script().resource_path)
			LogBatch.flush()
			while true:
				OS.delay_msec(200)


static var _made := 0  # marks made by this mission's begin (its log line)


## (main.gd, once the mission is built)
static func begin(main: Node, hud: Node, story: Node) -> void:
	_made = 0
	var layer := hud.get_parent()
	var top := hud
	while top.get_parent() != main:
		top = top.get_parent()  # (main's child the HUD is under: its layer, or the cockpit in VR)
	_mark_all(main, top.get_index() + 1)
	_mark_all(layer, hud.get_index() + 1)
	_mark_all(hud, 0)
	if story != null:
		_mark_all(story, 0)
	var last := Mark.new()
	last.id = Crash._step_id("a node after the mission's own (a mod's, or one with a later priority)")
	last.process_mode = Node.PROCESS_MODE_ALWAYS
	main.add_child(last, false, Node.INTERNAL_MODE_BACK)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--crashtest-freeze-in="):
			_test_stop(a.get_slice("=", 1), [main, layer, hud, story])
	LogBatch.out("FRAMEMARKS %d nodes after the HUD marked" % _made)


## (Crash, the base loaded)
static func base(lobby: Node) -> void:
	_made = 0
	_mark(lobby, "the base")
	_mark_base(lobby)
	Crash._marked = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--crashtest-freeze-in="):
			_test_stop(a.get_slice("=", 1), [lobby])
	LogBatch.out("FRAMEMARKS %d nodes of the base marked" % _made)


static func _mark_base(parent: Node) -> void:
	for n in parent.get_children():
		_mark_in_base(n)
	parent.child_entered_tree.connect(func(n: Node) -> void:
		if not n is Mark and not n is Stop:
			_mark_in_base.call_deferred(n))


## A plain container (no script) with something in it is gone into: its marks are its children's.
static func _mark_in_base(n) -> void:
	if not is_instance_valid(n) or not n.is_inside_tree() or n is Mark or n.has_meta("frame_mark"):
		return
	if n.get_script() != null:
		_mark(n, "the base")
	elif n is CanvasLayer:
		n.set_meta("frame_mark", true)
		_mark_base(n)


static func _mark_all(parent: Node, from: int) -> void:
	for n in parent.get_children().slice(from):
		_mark(n)
	parent.child_entered_tree.connect(func(n: Node) -> void:
		if not n is Mark and not n is Stop and n.get_script() != null:
			_mark.call_deferred(n))


static func _mark(n, whose := "after the HUD") -> void:
	if not is_instance_valid(n) or not n.is_inside_tree() or n is Mark or n.get_script() == null or n.has_meta("frame_mark"):
		return
	var file := String(n.get_script().resource_path)
	if file == "":
		var up: Script = n.get_parent().get_script()
		file = "an inner class's node under %s" % (up.resource_path.get_file() if up != null else String(n.get_parent().name))
	elif file.begins_with("res://scripts/"):
		file = file.get_file()  # (a mod's keeps its whole path)
	n.set_meta("frame_mark", true)
	var parent: Node = n.get_parent()
	var mk := _new(n, "%s or a node under it (%s)" % [file, whose])
	_made += 1
	parent.add_child(mk)
	parent.move_child(mk, n.get_index())
	n.tree_exiting.connect(mk.queue_free, CONNECT_ONE_SHOT)
	if n.process_priority != 0:
		n.add_child(_new(n, "a node that runs after %s" % file), false, Node.INTERNAL_MODE_BACK)


static func _new(n: Node, what: String) -> Mark:
	var mk := Mark.new()
	mk.id = Crash._step_id(what)
	mk.process_mode = Node.PROCESS_MODE_ALWAYS
	mk.process_priority = n.process_priority
	return mk


static func _test_stop(what: String, parents: Array) -> void:
	for p in parents:
		for n in (p.get_children() if p != null else []):
			if n.get_script() != null and String(n.get_script().resource_path).get_file() == what.get_slice(":", 0):
				var st := Stop.new()
				st.process_mode = Node.PROCESS_MODE_ALWAYS
				st.process_priority = n.process_priority
				if what.contains(":"):
					st.left = float(what.get_slice(":", 1))
				n.add_child(st, false, Node.INTERNAL_MODE_FRONT)  # (right behind the node itself, before its children)
				return
	push_error("--crashtest-freeze-in: no %s after the HUD" % what)
