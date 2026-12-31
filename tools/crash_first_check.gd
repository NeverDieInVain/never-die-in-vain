extends SceneTree
## Headless check of a crash report's "First errors" section (Crash._Firsts, 0.8.0: NDIV-9Q / 9S / 9T): made-up sessions whose
## graphics card dropped out, with thousands of errors after it, in a folder of their own; then the same flood in this session's
## own capture (a player note's log_tail.txt) and the Heavy Laser-class's hits on the log. Sends nothing (a tool run: BugSend is off).
##   Godot --headless --audio-driver Dummy --path . --script tools/crash_first_check.gd -- --crash-first-check
## Point APPDATA at an empty folder first. Prints CF lines and CRASH FIRST CHECK: PASS / FAIL last.

const DIR := "user://crash_test/first_check"
const CARD := "NDIV: device removed, Windows' reason 0x887a0006 (DEVICE_HUNG: a test). Noticed presenting, frame 5123."
const FLOOD := "%s ERROR: Can't make texture %d.\n   at: texture_create (drivers/d3d12/rendering_device_driver_d3d12.cpp:%d)\n"
var _crash: Node


class _NoMain:  # (HeavyLaser._init asks its main for this alone)
	var shots_dir := ""


var _fails := 0


func _initialize() -> void:
	await process_frame
	_crash = root.get_node("Crash")
	var keep_dir: String = _crash.dir
	_crash.dir = DIR
	for d in [DIR, "user://logs"]:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(d))
	var pre := "SESSION x\nGFX change: res sharp -> fsr2\nGFX change done\nGFX change: aa taa -> off\n12:00:01 WARNING: not an ERROR: only a warning\n   at: w (w.cpp:1)\n12:00:02 SCRIPT ERROR: Invalid access to 'x'.\n   at: _process (res://scripts/a.gd:10)\n"
	var card := "12:00:05 ERROR: %s\n   at: note_removed (drivers/d3d12/x.cpp:88)\n" % CARD
	var flood := ""
	for i in 5000:
		flood += FLOOD % ["12:00:06", i, 700]
	_show(_report("flood", pre + card + flood, ""))
	var t := _report("flood", pre + card + flood, "")
	_check("the card's line, once, near the top", _section(t).count(CARD) == 1 and t.find(CARD) < 3000, "at %d" % t.find(CARD))
	_check("the first error, with its time", _section(t).contains("12:00:02 SCRIPT ERROR: Invalid access"))
	_check("the flood's error once", _section(t).count("Can't make texture") == 1)
	_check("no warning among them", not _section(t).contains("only a warning"))
	_check("the graphics changes", _section(t).contains("GFX change: res sharp -> fsr2\nGFX change: aa taa -> off"))
	# the card's line only in Godot's own log (a main thread that stopped never wrote ours)
	t = _report("godot", pre, "ERROR: %s\n   at: note_removed (drivers/d3d12/x.cpp:88)\n" % CARD + flood.replace("12:00:06 ", ""))
	_check("the card's line from Godot's log", _section(t).contains(CARD))
	_check("the same script error once", _section(t).count("Invalid access") == 1)
	# the line deep in a long log, across the pieces' edges, zero bytes in it
	var calm := "STORY a quiet line of the mission's log with nothing wrong in it, é and all\n".repeat(400000)
	t = _report("long", pre + calm + card + flood.repeat(20), "", true)
	_check("the card's line deep in a %d MB log" % (calm.length() / 1048576), _section(t).contains(CARD) and not _section(t).contains("too long"))
	t = _report("many", pre + _nils(40) + card + flood, "")
	_check("the card's line first, after 40 others", _section(t).contains("lines:\n12:00:05 ERROR: NDIV: device removed") and _section(t).count("NDIV: ") == 6)
	t = _report("clean", "SESSION x\nSTORY all well\n", "")
	_check("nothing to say, no section", _section(t) == "")
	_check("no log at all", _report("none", "", "") != "")
	_crash.dir = keep_dir
	# this session: the flood in one frame, more than the log keeps between two writes
	for i in 4500:
		_crash._capture("12:00:06 ERROR: before %d\n   at: b (b.cpp:1)" % i, true)
	_crash._capture(card.strip_edges(), true)
	for i in 5000:
		_crash._capture((FLOOD % ["12:00:07", i, 700]).strip_edges(), true)
	_crash._capture_line("GFX change: aa off -> fxaa\n")
	var tail: String = _crash.log_tail(400)
	_check("a player note's log tail", tail.contains(CARD) and tail.contains("before 0") and tail.contains("aa off -> fxaa") and tail.split("\n", false).size() <= 401, "%d lines" % tail.split("\n", false).size())
	_check("the card's line in this session's log", FileAccess.get_file_as_string(_crash._log_path).contains(CARD))
	_laser()
	print("CRASH FIRST CHECK: %s (%d fail(s))" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)


func _nils(n: int) -> String:
	var s := ""
	for i in n:
		s += "12:00:03 ERROR: NDIV: a Nil where a script needs a Array, taken as empty: f%d() at res://a.gd:1.\n   at: x (y.cpp:1)\n" % i
	return s


## A crashed session with these logs, and the report the next start writes about it.
func _report(name: String, own: String, godot: String, zeros := false) -> String:
	for f in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(DIR.path_join(f)))
	var sid := "20260101_000000_3999%d" % (900 + name.hash() % 90)
	_put(DIR.path_join("session_%s.lock" % sid), JSON.stringify({"session": sid, "pid": 3999996, "version": "a test", "watch": true,
		"started_unix": Time.get_unix_time_from_system() - 60.0, "renderer": "gl_compatibility (opengl3), API 3.3", "scene": "res://main.tscn"}).to_utf8_buffer())
	var b := own.to_utf8_buffer()
	if zeros:
		b[b.size() / 2] = 0
	if not b.is_empty():
		_put(DIR.path_join("session_%s.log" % sid), b)
	var lg := "user://logs/first_check_%s.log" % name
	if godot != "":
		_put(lg, ("SESSION %s\n" % sid + godot).to_utf8_buffer())
	_crash.crash_report = ""
	var t0 := Time.get_ticks_msec()
	_crash._check_previous()
	print("CF %s: report written in %d ms (%d KB of log)" % [name, Time.get_ticks_msec() - t0, b.size() / 1024])
	if godot != "":
		DirAccess.remove_absolute(ProjectSettings.globalize_path(lg))
	_put(DIR.path_join("again.txt"), b)
	var firsts = _crash._Firsts.new()
	t0 = Time.get_ticks_msec()
	firsts.read(DIR.path_join("again.txt"), t0 + 10000)
	print("CF %s: of that, finding the first errors %d ms" % [name, Time.get_ticks_msec() - t0])
	return FileAccess.get_file_as_string(_crash.crash_report) if _crash.crash_report != "" else ""


func _put(path: String, b: PackedByteArray) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(b)
	f.close()


func _section(t: String) -> String:
	var a := t.find("--- First errors")
	return t.substr(a, t.find("\n--- ", a + 5) - a) if a >= 0 else ""


func _show(t: String) -> void:
	print("CF the section:\n%s" % _section(t))


## Forty rounds of the 36 mm in a second, then the eye: a line at the first hit, one for the rest.
func _laser() -> void:
	var hl = load("res://scripts/heavy_laser.gd").new(_NoMain.new(), Vector3.ZERO, 0.0)
	var hp0: float = hl.hp
	var said := 0
	for i in 240:
		hl.t += 1.0 / 60.0
		if i < 40:
			hl._thud_t = hl.t  # (no sound or picture here)
			hl.hit("hide" if i < 30 else "eye", 1.0, Vector3.ZERO, Vector3.FORWARD)
		if hl._hits_new and hl.t - hl._hits_t >= hl.HITS_LOG_S:
			hl._log_hits()
			said += 1
	_check("the Heavy Laser-class's hits: two lines", said == 2 and hl.hp < hp0, "HP %.1f of %.0f" % [hl.hp, hp0])
	hl.free()


func _check(what: String, ok: bool, more := "") -> void:
	if not ok:
		_fails += 1
	print("CF %s  %s  %s" % ["PASS" if ok else "FAIL", what, more])
