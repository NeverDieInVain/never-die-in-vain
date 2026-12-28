extends Node
## THE ORBITAL DROP as a game operation's opening (the Developer 2026-12-21: "plug in the orbital strike option for each map ...
## as the start / map load"; "add it", for GAME OPERATIONS): the drop scene (scripts/dive/insertion.gd, Codex's) played over
## your own flight before the story's first beat. The change is "insertion": "orbital" (scripts/custom_missions/variant.gd),
## which has already put the flight's start on the landing zone and taken the pad, the hangar or the carrier out of the story.
## While it plays the story waits (Story.update returns while Story.orbital is set) and its nodes are held; main.gd's own
## ticks are the drop's to stop and start. Enter skips it, Esc twice is the way to the menu.
##
## IN A WING (the Developer 2026-12-24: "Build it for everyone"): every machine plays it over the whole flight, humans and AI, and
## the host keeps them together (the sortie event "odrop"; NET_PROTOCOL's 0.7.12 number covers it):
##   guest -> host  {"s": "ready"} its mission is built and it's in orbit, {"s": "down"} it has landed; each said again every
##                  SAY_S till it's answered
##   host -> guest  {"s": "wait"} heard, hold on; {"s": "start"} the drop begins; {"s": "go"} the mission starts, wherever your
##                  drop has got to
## The host starts the drop once everyone is ready, or START_WAIT after it is itself; the mission starts once everyone is down,
## or DOWN_WAIT after the host is. A guest not down by then is put on the ground at its own start. Only the host skips, for
## everyone. Only the host's plates kill (Descent._strike). A guest that hears nothing for HOST_SILENT stops waiting.
## One who leaves is no longer waited for. The host's node stays after the landing, to tell a guest still loading to go.

const DIVE := "res://scripts/dive/insertion.gd"
const LEAVE_S := 3.0  # (the drop's own "ESC AGAIN / MENU" shows this long)
const START_WAIT := 30.0  # s the host waits in orbit for the slowest to load
const DOWN_WAIT := 20.0  # s the host waits on the ground for the last ones down
const SAY_S := 1.0
const HOST_SILENT := 120.0  # (the host may still be loading: a link really lost is the host-left path, long before)

var story
var m
var dive: Node = null
var _begun := false
var _music := false
var _mute := false
var _esc_t := -100.0

var _wing := false  # in a wing, online
var _guests := {}  # (host) slot -> "", "ready", "down"
var _state := "orbit"  # orbit -> drop -> gone
var _wait_t := 0.0  # (host) s since I was ready, then since I was down; (guest) s since the host's last word
var _say_t := 0.0
var _test := {}  # (tests: --odrop-test=skip:<drop clock> | mute | leave:<drop clock> | shots:<folder>, one each)


static func wanted(mission: Dictionary) -> bool:
	var args := OS.get_cmdline_user_args()
	return bool(mission.get("orbital_drop", false)) and (DisplayServer.get_name() != "headless" or "--drop-headless" in args) \
		and ResourceLoader.exists(DIVE) and not "--no-drop" in args


func setup(p_story) -> void:
	name = "OrbitalDrop"
	story = p_story
	m = story.m
	process_mode = Node.PROCESS_MODE_ALWAYS  # (the story's own nodes are held meanwhile, and this is one)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--odrop-test="):
			_test[a.get_slice("=", 1).get_slice(":", 0)] = a.substr(a.find(":") + 1) if ":" in a else ""
	_wing = Net.online()
	if not _wing:
		return
	if Net.is_host():
		for s in m.remotes:
			if Net.is_human(s):
				_guests[s] = ""
	Net.sortie_ev.connect(_on_ev)
	Net.connection_failed.connect(_host_gone)


func _process(dt: float) -> void:
	if not _begun:
		_begin()
	elif _wing and dive != null and _state != "gone":
		_keep_together(minf(dt, 0.5))  # (a long stall counts as half a second: nobody's word could be read in it)
	if not _test.is_empty() and dive != null:
		_run_test()


## On the first frame after the build (main.gd holds its children till then): everything the drop reads is there.
func _begin() -> void:
	if not m.is_node_ready() or m.process_mode == Node.PROCESS_MODE_DISABLED:
		return
	_begun = true
	story.process_mode = Node.PROCESS_MODE_DISABLED  # (GROWS, REPEATS, the flights' orders: nothing runs before you're down)
	_music = m.music.playing
	_mute = m.lasers.mute
	dive = load(DIVE).new()
	dive.words = story.data.get("drop_radio", [])  # (a mission's own words on the way down: [[drop clock, radio line], ...])
	if _wing:
		dive.held = true
		dive.wait_down = true
		dive.ui.can_skip = Net.is_host()
		if Net.is_host():
			dive.skip = _go.bind("the host skipped it")
	add_child(dive)
	dive.setup(m)
	if _wing:
		dive.ui.near_n = mini(dive.drop.ground.size(), 4)
		dive.ui.far_n = maxi(dive.drop.ground.size() - 4, 0)
	dive.tree_exiting.connect(_landed)
	LogBatch.out("ORBITAL DROP: %d TSFs to (%.0f, %.0f)" % [dive.drop.ground.size(), m.player.pos.x, m.player.pos.z])
	if _wing:
		LogBatch.out("ORBITAL DROP: in a wing, %s, slots %s%s" % ["host" if Net.is_host() else "guest",
			[Net.my_slot] + dive.drop.pilots.map(func(w): return w.slot), "" if _guests.is_empty() else ", waiting for %s" % [_guests.keys()]])
	if _state == "gone":
		dive.release()  # (the host's go came while I was still building)


func _keep_together(dt: float) -> void:
	if not dive.staged:
		return  # (still under the loading screen)
	_wait_t += dt
	if Net.is_host():
		for s in _guests.keys():
			if not Net.is_human(s):
				LogBatch.out("ORBITAL DROP: slot %d left, not waited for" % s)
				_guests.erase(s)
		if _state == "orbit":
			if _all(["ready", "down"]) or _wait_t >= START_WAIT:
				_start("everyone ready" if _all(["ready", "down"]) else "%.0f s waited, %s" % [START_WAIT, _guests])
				Net.send_sortie_ev("odrop", {"s": "start"})
		elif not dive.down:
			_wait_t = 0.0
		elif _all(["down"]) or _wait_t >= DOWN_WAIT:
			_go("everyone down" if _all(["down"]) else "%.0f s waited, %s" % [DOWN_WAIT, _guests])
		return
	_say_t -= dt
	if _say_t <= 0.0 and (dive.held or dive.down):
		_say_t = SAY_S
		if not _test.has("mute"):
			Net.send_sortie_ev("odrop", {"s": "down" if dive.down else "ready"})
	if not dive.held and not dive.down:
		_wait_t = 0.0
	elif _wait_t >= HOST_SILENT:
		_wait_t = 0.0
		if dive.held:
			_start("no word from the host")
		else:
			_release("no word from the host")


func _all(states: Array) -> bool:
	return _guests.values().all(func(v): return v in states)


func _start(why: String) -> void:
	_state = "drop"
	_wait_t = 0.0
	dive.held = false
	LogBatch.out("ORBITAL DROP: away (%s)" % why)


## The host: the mission starts, for everyone.
func _go(why: String) -> void:
	if _state == "gone":
		return
	Net.send_sortie_ev("odrop", {"s": "go"})  # (before anything the story sends)
	_release(why)


func _release(why: String) -> void:
	_state = "gone"
	LogBatch.out("ORBITAL DROP: go (%s)%s" % [why, "" if dive == null or dive.down else ", put on the ground"])
	if dive != null:
		dive.release()


func _on_ev(kind: String, d: Dictionary, from_slot: int) -> void:
	if kind != "odrop":
		return
	var s := String(d.get("s", ""))
	if not Net.is_host():
		_wait_t = 0.0
		if s == "start" and _state == "orbit" and dive != null:
			_start("the host's word")
		elif s == "go" and _state != "gone":
			_release("the host's word")
		return
	if not s in ["ready", "down"]:
		return
	if _guests.has(from_slot) and _guests[from_slot] != "down" and _guests[from_slot] != s:
		_guests[from_slot] = s
		LogBatch.out("ORBITAL DROP: slot %d %s" % [from_slot, s])
	var answer := "go" if _state == "gone" else ("start" if _state == "drop" and s == "ready" else "wait")
	Net.send_sortie_ev("odrop", {"s": answer}, from_slot)


## The host left mid-drop: main_net's handler, before this one, is already on its way home (or gone). The drop just stops.
func _host_gone() -> void:
	if _state == "gone":
		return
	_state = "gone"
	LogBatch.out("ORBITAL DROP: over (the host is lost)")
	if dive != null and m.is_inside_tree():
		dive.quit()


func _input(e: InputEvent) -> void:
	if dive == null or not (e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE):
		return
	get_viewport().set_input_as_handled()  # (the pause menu would open under the drop's picture)
	var now := Time.get_ticks_msec() * 0.001
	if now - _esc_t < LEAVE_S:
		m.pause_menu.to_main_menu()
	_esc_t = now


func _landed() -> void:
	if not m.is_inside_tree() or not dive.is_queued_for_deletion():
		return  # (the mission left mid-drop)
	dive = null
	m.lasers.mute = _mute
	if _music:
		m.music.play()
	story.process_mode = Node.PROCESS_MODE_INHERIT
	story.orbital = null
	LogBatch.out("ORBITAL DROP: down at %.1f, the story starts" % m.mission_t)
	if "--drop-headless" in OS.get_cmdline_user_args():
		_count()
	if not (_wing and Net.is_host()):
		queue_free()  # (the host's stays: a guest still loading asks it)


# --- tests ---

## The BETA alive and a sum of which, now and 6 s on: a guest's must be the host's.
func _count() -> void:
	for t in [1.0, 6.0]:
		get_tree().create_timer(t).timeout.connect(_print_count.bind(m, t))


static func _print_count(main, t: float) -> void:
	if not is_instance_valid(main):
		return
	var n := 0
	var sum := 0
	for c in main.swarm.creatures:
		if main.swarm.balive(c):
			n += 1
			sum = (sum * 31 + int(c["id"]) + 1) & 0x7fffffff
	var at: Vector3 = main.player.pos
	LogBatch.out("ORBITAL DROP COUNT +%.0f s: slot %d, %d BETA alive of %d, sum %d, me at (%.0f, %.0f, %.0f), story %s" % [t, Net.my_slot, n,
		main.swarm.creatures.size(), sum, at.x, at.y, at.z, String(main.story.beat.get("id", "?")) if main.story != null else "-"])


func _run_test() -> void:
	if _test.has("skip") and dive.clock >= float(_test["skip"]):
		_test.erase("skip")
		var e := InputEventKey.new()
		e.keycode = KEY_ENTER
		e.pressed = true
		LogBatch.out("ORBITAL DROP TEST: Enter at %.1f" % dive.clock)
		dive._input(e)
	elif _test.has("leave") and dive.clock >= float(_test["leave"]):
		_test.erase("leave")
		LogBatch.out("ORBITAL DROP TEST: to the menu at %.1f" % dive.clock)
		m.pause_menu.to_main_menu()
	elif _test.has("shots"):
		var at: Array = [-2.0, 7.0, 14.2, 21.5, 23.2, 31.6, 33.2, 35.3]
		var i := int(_test.get("shot_i", 0))
		if i < at.size() and dive.clock >= at[i]:
			_test["shot_i"] = i + 1
			await RenderingServer.frame_post_draw
			if is_inside_tree():
				get_viewport().get_texture().get_image().save_png("%s/drop_%d_slot%d.png" % [_test["shots"], i, Net.my_slot])
