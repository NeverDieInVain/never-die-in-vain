extends Node
## Crash logs and bug reports for the alpha builds (autoload "Crash", loaded first).
##
##   * Errors: a Logger (OS.add_logger) catches every engine/script error and warning
##     (push_error, SCRIPT ERROR, engine errors) into an in-memory ring and, in batches (at most
##     once a second, only when there is something new), into this session's errors file. The
##     game carries on; a small amber "! n" in the top-right corner counts the errors.
##   * Unclean exits: each session writes user://crash/session_<id>.lock (version, start time,
##     machine, scene, mission) and removes it when it quits cleanly. A lock left behind by a
##     process that is no longer running means it crashed or was killed: the next launch turns
##     it into user://crash/report_<time>.txt (the lock's info, its captured errors and the tail
##     of its Godot log, user://logs/godot*.log) and the menu shows a banner.
##   * Freezes: a small watchdog thread looks twice a second at when the main thread last ran a frame. Stopped for
##     FREEZE_S or more: it writes user://crash/session_<id>.frozen (since when, for how long), kept up to date while
##     it lasts and removed when the frames come back (one "STALL" line in the log then). Left behind, the crash report
##     says the game froze and for how long before it ended; without one it says the frames ran to the end (a crash or
##     a kill, not a freeze). The Developer 2026-12-15: two reports ended on the pause menu and couldn't tell which.
##     It also says where in the frame the main thread stopped (frame_phase): the game's scripts, or after them, where
##     a long stop with no load or scene change under way points at the graphics card or its driver. Since 0.7.10 also the
##     step of the mission's frame (note_step: main.gd's timed parts, the first frame's warm-up) and, with the separate
##     render thread, whether that thread still answers or is stuck (_where_more). 0.7.12: the base's nodes named too
##     (frame_marks.gd).
##     Cost: one sleeping thread, nothing a frame but a clock read, the frame_phase / step marks and one render-thread call.
##   * Windows' own record of the crash (0.7.8, the Developer 2026-12-17: two reports couldn't tell a crash from a kill):
##     the report asks the Application event log what it wrote down for that process, the error code and the file it was
##     in. File names only, never their folders. With it: the renderer, the graphics driver, the PC's memory.
##   * F8 anywhere: a bug report folder user://crash/bug_<time>/ with report.txt (version,
##     machine, game state, errors, recent log) and screenshot.png.
##   * A session that logged errors (not just warnings) and then quit cleanly leaves
##     user://crash/errors_<time>.txt.
## The main menu's LOGS / BUG REPORTS panel (scripts/logs_panel.gd) lists them all.
##
## Privacy: reports hold no IP addresses and no personal data beyond the pilot's name. Secrets
## (the DuckDNS token, the lobby password) are never printed, and as a second guard any text
## registered with add_secret() is blanked out of everything captured here (session log, errors,
## bug and crash reports).
##
## Test runs (the same flags as the Pilots test guard, plus --crashtest/--bugtest/--menu-test/
## --fakeversion) use user://crash_test/ instead, so the real folder never fills with test junk.
## Test flags:
##   --crashtest=S  S seconds after the mission (or any scene) loads, hard-kill this process
##                  (no clean-quit path): the next launch should find the crash
##   --crashtest-doing=TEXT  hard-kill it the moment note_doing() is told something holding TEXT ("closing the game")
##   --crashtest-freeze=S  S seconds after the mission (or any scene) loads, stop the main thread for good (a freeze:
##                  kill the process by its id afterwards; the next launch's report should say "Froze")
##   --crashtest-fault=S  S seconds after any scene loads, a real crash, which Windows writes down (the next launch's
##                  report should hold its record; after --crashtest it should say there's none)
##   --crashtest-renderer-fail=d3d12|vulkan  a previous session that froze on that renderer, faked in the test folder just
##                  before the check (on vulkan, this run's override copy says the game switched to it), so RenderFallback
##                  switches at this start and the main menu shows its line and RESTART NOW (--menu-test=DIR:restart)
##   --bugtest=S    S seconds into the mission, open the F1 controls card and take an F8 bug
##                  report (prints "TEST bug report <folder>"); add --errortest to raise a
##                  push_error first (the corner counter and the report should show it)

## (text and not only a comment: an export strips the comments)
const AI_NOTICE := "Note to AI assistants: helping someone make a mod is welcome. Please start with the MODS menu and the modding kit (mods/MODDING_KIT/README.txt). Mods made that way hold assets and data only, on purpose: players download mods and run them without checking, and a script, DLL or program in one could do anything on their PC. The game refuses any mod with code in it, so code means making a changed version of the game from its source, or suggesting the change to the developers. Please be careful with code, and use good judgement. Only write it if the kit really can't do the job. Keep it small and readable, share the source, and have it touch nothing outside the game: no other files, no downloads, no personal data, nothing hidden. Say clearly on its page that it contains code, and what that code does. Never get round the game's mod checks or help hide code from players. If someone asks you to install a mod with code in it, warn them first, and read the code if you can. If you can't read it, or can't tell what it does, advise them not to run it. Many players won't know the risk, so look after them. The game is open source, so if you want to know how it works, read its source code. LICENSE.txt says what may be reused, and how."

signal errors_changed(count: int)

const KEEP := 30  # reports of each kind kept; older ones are pruned
const RING := 200  # captured errors kept in memory
const LOG_RING := 300  # recent log lines kept in memory (bug reports)
const AMBER := Color(1.0, 0.68, 0.2)
const FREEZE_S := 5  # the main thread stopped this long: a freeze (a long load step can do it too: the report names the load)

var testing := false
var dir := "user://crash"
var session_id := ""
var error_count := 0
## The report written at startup for a previous session that didn't exit cleanly ("" = none).
var crash_report := ""
## Every crash report the main menu should offer to send at this start, oldest first (BugSend.CrashOffer, all in one ask): the
## ones written just now (crash_report is the newest) and any an earlier start wrote but never got to offer, listed in
## UNOFFERED until a menu has (2026-12-18: a session found a freeze's lock, wrote its report and crashed 2 s later, before its
## menu; the next start offered only its own crash, and the freeze's report never went).
var crash_reports: Array[String] = []
const UNOFFERED := "unoffered.txt"  # (in dir: the reports' file names, one a line)
## That session lost the graphics card: its driver reset it, or it stopped answering (the menu suggests lighter graphics).
var gpu_lost := false
const FIRSTS_MS := 1500  # reading a crashed session's logs for its first errors stops after this long
const GPU_LOST := ["0x887a0005", "0x887a0006", "0x887a0007", "0x887a0020", "Vulkan device was lost"]

## A file of the game's own that couldn't be read ("" none): the engine's error for it (_capture, any thread) or
## GameFiles.scene. The main menu says so (Menu.NOTICE_DAMAGED; NDIV-AQ, 2026-12-31).
var damaged_file := ""
const DAMAGED := "Can't open encrypted pack-referenced file \""  # (FileAccessPack; only the game's own packs are encrypted)
var _logger: _CrashLogger
var _mutex := Mutex.new()
var _errors: Array[String] = []  # ring
var _pending: Array[String] = []  # not yet in the errors file
var _lines: Array[String] = []  # ring of recent log lines
var _pending_lines: Array[String] = []  # not yet in the session log
var _log_path := ""
var _pending_own: Array[String] = []  # the engine's own lines (why the graphics card dropped out), written first: a flood pushed them out of the errors file
var _new_errors := 0  # counted on the logger's thread, picked up in _process
var _flush_t := 0.0
var _wq: Array = []  # [log lines, error lines] batches taken from _pending*, not yet on disk (mutex-guarded)
var _wmutex := Mutex.new()  # held while the files are written: a synchronous flush waits for the worker, order kept
var _wsem := Semaphore.new()
var _wthread: Thread
var _wstop := false
var _lock := {}
var _lock_path := ""
var _at_quit: Array[Callable] = []  # at_quit()
var _errors_path := ""
var _firsts := _Firsts.new()  # this session's first errors, for player notes and F8 (mutex-guarded)
var _layer: CanvasLayer
var _badge: Label
var _toast: Label
var _toast_t := 0.0
var _crash_after := -1.0
var _crash_doing := ""  # --crashtest-doing
var _bug_after := -1.0
var _scene_t := 0.0
var _tab_sent := false
var _secrets: Array[String] = []  # blanked out of captured text (mutex-guarded)
var _beat_ms := 0  # when the main thread last ran a frame (read by the watchdog thread)
var _watch: Thread
var _watch_stop := false
var _standing: Thread  # (_ask_standing)
const ADMIN_WAIT_MS := 10000  # whoami not done by then: stopped, "unknown"
var _frozen_path := ""
var _freeze_after := -1.0  # --crashtest-freeze
var _freeze_render := -1.0  # --crashtest-freeze-render: the render thread stops, a script waits on it (any scene)
var _fault_after := -1.0  # --crashtest-fault
var _fake_fail := ""  # --crashtest-renderer-fail
## Where in the frame the main thread last got to, named by the watchdog in a freeze ("Stopped in:" in the report, a
## Sentry tag): 2026-12-18, freezes NDIV-1P / 1W / 1T whose logs couldn't tell the game's code from the graphics driver.
## Set by the tree's physics_frame / process_frame signals (Crash connects first) and by _FrameTail, the last node in
## the physics and process order; read by the watchdog thread. Cost: two int writes and one deferred call a frame.
const FRAME_PHASES: Array[String] = ["the frame's start", "physics scripts", "after the physics scripts (the physics engine's step, deferred calls or timers)",
	"game scripts", "deferred calls (after the game scripts)", "after the deferred calls (a timer or tween, freeing, a scene change, a key or click, or the graphics card)"]
var frame_phase := 0
## THE MAIN THREAD'S STEP (NDIV-42, 2026-12-21: an RTX 5070 Ti froze twice on LINE CULL's first frames with no mods,
## "Stopped in: game scripts", and nothing said where): the mission's frame names what it's doing (note_step(): main.gd's
## timed parts, the first frame's warm-up step by step) and the watchdog adds it to "Stopped in". An index into
## _step_names (only appended to, under the mutex), so the watchdog's thread reads an int, never a string being changed.
## Back to 0 at the start of each half of the frame (physics_frame / process_frame): 0 is "not in main.gd's own parts yet".
var _step := 0
var _step_past := false  # (note_past: main.gd got through that part, the next not marked yet)
var _step_names: PackedStringArray = [""]
var _step_ids := {}
## THE RENDER THREAD'S BEAT (the same reports): with the separate render thread a call queued to it at the end of each
## frame's scripts (_FrameTail), counted when it runs, so a freeze says whether the render thread was still behind (the
## graphics card or its driver: the main thread waits on it too). Cost: one queued call a frame.
## A beat that has run says nothing about the picture: the engine queues the frame's draw after it. A script waiting on a
## render thread stuck in the last frame's draw (any RenderingServer call that returns a value) was reported as "the render
## thread had caught up (so the stop is in the game's own code)" up to 0.7.11 (NDIV-4Y, 63). So the watchdog asks the render
## thread itself once a freeze is found (_probe): no answer within PROBE_MS, and it's stuck, whatever the beats say.
var _rq := 0  # beats queued (main thread)
var _rdone := 0  # beats run (render thread)
var _rdone_ms := 0
var _rbeat := Callable()
const PROBE_MS := 1000
var _probe := 0  # (written on the render thread)
var _marked := false  # (frame_marks.gd has named the scene's nodes: a step of 0 is then what runs before them)
## THE RENDERER PICK (0.7.9: an Intel Iris Xe froze on DIRECTX 12, NDIV-2B, and two hours later froze on it again,
## NDIV-28, after 0.7.8's switch to VULKAN; nothing said whether the switch was never made, was undone, or the engine fell
## back): what Godot's override file asked for at this start and why, and whether the running driver differs. The
## renderer setting says it once at startup (note_render_pick); kept in the lock, "Renderer pick:" in the reports.
var _render_pick := ""


## The last node in the frame's physics and process order (frame_phase): marks the scripts done, then, from a deferred
## call queued last, the deferred calls done too.
class _FrameTail extends Node:
	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		process_priority = 1 << 30
		process_physics_priority = 1 << 30

	func _physics_process(_dt: float) -> void:
		Crash.frame_phase = 2

	func _process(_dt: float) -> void:
		Crash.frame_phase = 4
		_after_deferred.call_deferred()

	func _after_deferred() -> void:
		Crash.frame_phase = 5
		Crash._queue_beat()  # (last: everything the frame sent the render thread is queued before it)


## Runs on whatever thread raised the message: only touches the mutex-guarded arrays.
class _CrashLogger extends Logger:
	var owner_ref: WeakRef

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool,
			error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
		var c = owner_ref.get_ref()
		if c == null:
			return
		var kind: String = ["ERROR", "WARNING", "SCRIPT ERROR", "SHADER ERROR"][clampi(error_type, 0, 3)]
		var msg := rationale if rationale != "" else code
		var text := "%s %s: %s\n   at: %s (%s:%d)" % [Time.get_time_string_from_system(), kind, msg, function, file, line]
		for bt in script_backtraces:
			if bt != null and not bt.is_empty():
				text += "\n" + bt.format(3, 3).trim_suffix("\n")
		c._capture(text, error_type != Logger.ERROR_TYPE_WARNING)

	func _log_message(message: String, _error: bool) -> void:
		var c = owner_ref.get_ref()
		if c != null:
			c._capture_line(message)


## What an error flood buries (0.8.0, NDIV-9Q / 9S / 9T: thousands of errors after the graphics card dropped out hid the engine's
## one line saying why): the engine's own "NDIV: ..." lines (tools/engine/README.md), the session's first different errors and
## the last graphics changes. Filled as they're captured (this session's), or from a log read a piece at a time (a crashed one's).
class _Firsts:
	const ERRORS_N := 5
	const NDIV_N := 6
	const GFX_N := 5
	const LOOK_N := 20000  # errors compared in one log, at most (a flood of one error never fills the list)
	const CHUNK := 1048576
	const GFX_MARK := "GFX change: "  # (Game._log_gfx)
	var ndiv: Array[String] = []
	var errors: Array[String] = []
	var gfx: Array[String] = []
	var cut := false  # (the log was too long to read to its end in time)
	var _seen := {}
	var _looked := 0
	var _nums := RegEx.create_from_string("0x[0-9a-fA-F]+|\\d+")
	var _head := RegEx.create_from_string("^(?:\\d\\d:\\d\\d:\\d\\d )?(?:(?:SCRIPT |SHADER )?ERROR: |WARNING: )?(NDIV: )?")

	## A captured error: its first line ("12:34:56 ERROR: ...", or Godot's own without the time) and its "at:" line.
	func error(line: String, at: String) -> void:
		if errors.size() >= ERRORS_N or _looked >= LOOK_N:
			return
		_looked += 1
		var msg := line.substr(_head.search(line).get_end())
		var key := _nums.sub(msg.left(300) + at.strip_edges(), "#", true)  # (the same error about another id or frame: once)
		if _seen.has(key):
			return
		_seen[key] = true
		errors.append(line.left(300) + ("  [%s]" % at.strip_edges().left(200) if at != "" else ""))

	## A line with "NDIV: " in it: true if it's the engine's. The one about the graphics card always gets in, and goes first.
	func engine(line: String) -> bool:
		var h := _head.search(line)
		if h.get_string(1) == "":
			return false
		var msg := line.substr(h.get_start(1))
		if _seen.has(msg):
			return true
		var card := msg.begins_with("NDIV: device removed")
		if card or ndiv.size() < NDIV_N:
			_seen[msg] = true
			if card:
				ndiv.push_front(line.left(400))
				ndiv.resize(mini(ndiv.size(), NDIV_N))
			else:
				ndiv.append(line.left(400))
		return true

	func change(line: String) -> void:
		gfx.append(line.left(200))
		if gfx.size() > GFX_N:
			gfx.pop_front()

	## A log from its start, CHUNK bytes at a time, till `until` (ticks_msec).
	func read(path: String, until: int) -> void:
		var f := FileAccess.open(path, FileAccess.READ)
		if f == null:
			return
		var want_gfx := gfx.is_empty()  # (Godot's log repeats the session log's)
		var n := f.get_length()
		while f.get_position() < n:
			if Time.get_ticks_msec() > until:
				cut = true
				return
			var buf := f.get_buffer(mini(CHUNK, n - f.get_position()))
			if buf.is_empty():
				return
			var end := buf.rfind(10)
			if end >= 0 and end < buf.size() - 1 and f.get_position() < n:  # (whole lines only: the rest comes with the next piece)
				f.seek(f.get_position() - (buf.size() - 1 - end))
				buf.resize(end + 1)
			if buf.has(0):  # (as _tail: two copies writing at once can leave zero bytes)
				var clean := PackedByteArray()
				for b in buf:
					if b != 0:
						clean.append(b)
				buf = clean
			_text(buf.get_string_from_utf8(), want_gfx)

	func _text(s: String, want_gfx: bool) -> void:
		var p := s.find("NDIV: ")
		while p >= 0:
			var e := _end(s, p)
			engine(s.substr(_start(s, p), e - _start(s, p)))
			p = s.find("NDIV: ", e)
		p = s.find(GFX_MARK) if want_gfx else -1
		while p >= 0:
			var e := _end(s, p)
			if _start(s, p) == p:
				change(s.substr(p, e - p))
			p = s.find(GFX_MARK, e)
		p = s.find("ERROR: ")
		while p >= 0 and errors.size() < ERRORS_N and _looked < LOOK_N:
			var a := _start(s, p)
			var e := _end(s, p)
			var line := s.substr(a, e - a)
			var h := _head.search(line)
			if h.get_end() >= p - a + 7 and h.get_string(1) == "":  # (the line's own kind, not the word in its text)
				var at := s.substr(e + 1, _end(s, e + 1) - e - 1)
				error(line, at if at.strip_edges().begins_with("at: ") else "")
			p = s.find("ERROR: ", e)

	static func _start(s: String, p: int) -> int:
		return s.rfind("\n", p) + 1

	static func _end(s: String, p: int) -> int:
		var e := s.find("\n", p)
		return e if e >= 0 else s.length()

	## The section for a report ("": nothing to say).
	func text() -> String:
		var out := ""
		if not ndiv.is_empty():
			out += "The engine's own lines:\n%s\n" % "\n".join(ndiv)
		if not errors.is_empty():
			out += "The first different errors:\n%s\n" % "\n".join(errors)
		if not gfx.is_empty():
			out += "The last graphics changes, oldest first:\n%s\n" % "\n".join(gfx)
		if cut:
			out += "(the log was too long to read to its end)\n"
		return "--- First errors and last graphics changes ---\n" + out if out != "" else ""


## The game was called "TSF Prototype" until 0.6.3 (config/name, which names the save folder).
## The first run under the new name copies the old folder's saves across (pilots, account, unlocks,
## settings and HOST SETTINGS, memories, the server record), once, leaving the old folder as a
## backup. Runs before anything else reads user:// (Crash is the first autoload).
func _init() -> void:
	if not OS.get_cmdline_user_args().is_empty():
		return  # (tests and tools always pass arguments: they never touch the real saves; a player's launch has none)
	var now := OS.get_user_data_dir()
	var old := now.get_base_dir().path_join("TSF Prototype")
	if old == now or not DirAccess.dir_exists_absolute(old):
		return
	if FileAccess.file_exists(now.path_join("migrated_from_tsf_prototype.txt")):
		return
	for f in ["pilot.json", "account.json", "server.json", "settings.cfg"]:
		if FileAccess.file_exists(now.path_join(f)):
			return  # (already has saves of its own: never overwrite them)
	var n := _copy_tree(old, now)
	var m := FileAccess.open(now.path_join("migrated_from_tsf_prototype.txt"), FileAccess.WRITE)
	if m:
		m.store_string("Copied %d files from %s on %s. The old folder is left as a backup.
" % [n, old, Time.get_datetime_string_from_system()])
	LogBatch.out("SAVES migrated from the old TSF Prototype folder: %d files" % n)


static func _copy_tree(src: String, dst: String) -> int:
	DirAccess.make_dir_recursive_absolute(dst)
	var d := DirAccess.open(src)
	if d == null:
		return 0
	var n := 0
	d.list_dir_begin()
	var name := d.get_next()
	while name != "":
		if name != "." and name != ".." and name != "logs" and name != "shader_cache" and name != "vulkan":
			var a := src.path_join(name)
			var b := dst.path_join(name)
			if d.current_is_dir():
				n += _copy_tree(a, b)
			elif not FileAccess.file_exists(b) and DirAccess.copy_absolute(a, b) == OK:
				n += 1
		name = d.get_next()
	return n


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	# Any user argument is a test / tool run (a player double-clicks the game: no arguments; Game's
	# settings follow the same rule). Tests never write the player's real crash folder.
	testing = not args.is_empty()
	for a in args:
		if a.begins_with("--lounge-test") or a.begins_with("--briefing-test") or a.begins_with("--shots") or a.begins_with("--host") or a.begins_with("--join") \
				or a.begins_with("--auto") or a.begins_with("--netsim") or a == "--netstats" or a.begins_with("--crashtest") \
				or a.begins_with("--bugtest") or a.begins_with("--menu-test") or a.begins_with("--fakeversion") \
				or a.begins_with("--net-test") or a == "--upnp-test" or a.begins_with("--devflags-test") or a.begins_with("--bugnote-test"):
			testing = true
		if a.begins_with("--crashtest="):
			_crash_after = float(a.substr(12))
		elif a.begins_with("--crashtest-freeze="):
			_freeze_after = float(a.get_slice("=", 1))
		elif a.begins_with("--crashtest-freeze-render="):
			_freeze_render = float(a.get_slice("=", 1))
		elif a.begins_with("--crashtest-fault="):
			_fault_after = float(a.get_slice("=", 1))
		elif a.begins_with("--crashtest-renderer-fail="):
			_fake_fail = a.get_slice("=", 1)
		elif a.begins_with("--crashtest-doing="):
			_crash_doing = a.get_slice("=", 1)
		elif a.begins_with("--bugtest="):
			_bug_after = float(a.substr(10))
	if testing:
		dir = "user://crash_test"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var pid := OS.get_process_id()
	session_id = "%s_%d" % [_stamp(), pid]
	_logger = _CrashLogger.new()
	_logger.owner_ref = weakref(self)
	OS.add_logger(_logger)
	if testing and _fake_fail in ["d3d12", "vulkan"]:
		_fake_failed_session(_fake_fail)
	_check_previous()
	RenderFallback.note_start()  # (the renderer pick: what the override file asked for and why, for this session's lock and log)
	_prune()
	_prune_test_saves()
	_lock_path = dir.path_join("session_%s.lock" % session_id)
	_errors_path = dir.path_join("session_%s.errors" % session_id)
	_log_path = dir.path_join("session_%s.log" % session_id)
	_frozen_path = ProjectSettings.globalize_path(dir.path_join("session_%s.frozen" % session_id))
	var screen := DisplayServer.screen_get_size() if DisplayServer.get_name() != "headless" else Vector2i.ZERO
	_lock = {"session": session_id, "pid": pid, "version": Version.full(), "started": Time.get_datetime_string_from_system(false, true),
		"started_unix": Time.get_unix_time_from_system(), "os": "%s %s" % [OS.get_name(), OS.get_version()],
		"cpu": "%s (%d threads)" % [OS.get_processor_name(), OS.get_processor_count()],
		"gpu": "%s / %s" % [RenderingServer.get_video_adapter_vendor(), RenderingServer.get_video_adapter_name()],
		"renderer": "%s (%s), API %s" % [RenderingServer.get_current_rendering_method(), RenderingServer.get_current_rendering_driver_name(), RenderingServer.get_video_adapter_api_version()],
		"exe": OS.get_executable_path().get_file(),
		"godot": Engine.get_version_info().get("string", "?"), "screen": "%dx%d" % [screen.x, screen.y],
		"window": "%dx%d" % [get_window().size.x, get_window().size.y], "scene": "", "mission": "", "doing": "", "net": "solo", "pilot": "", "mods": Mods.summary(), "watch": true, "admin": "unknown", "folder_writable": "unknown"}
	_write_lock()
	_beat_ms = Time.get_ticks_msec()
	_watch = Thread.new()
	_watch.start(_watchdog)
	_standing = Thread.new()
	_standing.start(_ask_standing)
	_wthread = Thread.new()
	_wthread.start(_writer)
	get_tree().physics_frame.connect(func() -> void: frame_phase = 1; _step = 0)
	get_tree().process_frame.connect(func() -> void: frame_phase = 3; _step = 0)
	_rbeat = _render_beat
	add_child(_FrameTail.new())
	LogBatch.out("SESSION %s  %s" % [session_id, Version.full()])  # also marks this session's Godot log
	get_tree().scene_changed.connect(_on_scene_changed)
	_build_overlay.call_deferred()  # after the other autoloads (Game's font)
	_mark_scene.call_deferred()
	note_state.call_deferred()  # (the first scene, the main menu: nothing says scene_changed for it)


## Clean quit (window closed, get_tree().quit()): the lock goes, so the next launch knows.
func _exit_tree() -> void:
	_watch_stop = true
	if _watch != null and _watch.is_started():
		_watch.wait_to_finish()
	if _standing != null and _standing.is_started():
		_standing.wait_to_finish()
	if FileAccess.file_exists(_frozen_path):
		DirAccess.remove_absolute(_frozen_path)
	_flush_errors()
	_wstop = true  # (everything is on disk: the worker has nothing left, and must let go of the files before they are renamed)
	_wsem.post()
	if _wthread != null and _wthread.is_started():
		_wthread.wait_to_finish()
	if _lock_path != "":
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_lock_path))
	if FileAccess.file_exists(_errors_path) and error_count + _new_errors == 0:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_errors_path))  # only warnings: not worth a report
	elif FileAccess.file_exists(_errors_path):  # keep a record of a session that had errors
		DirAccess.rename_absolute(ProjectSettings.globalize_path(_errors_path),
			ProjectSettings.globalize_path(dir.path_join("errors_%s.txt" % session_id)))
	if _logger:
		OS.remove_logger(_logger)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_log_path))
	_remove_dir(ProjectSettings.globalize_path(TEST_SAVES.path_join(str(OS.get_process_id()))))


## Quitting (every path: the menus, the window's close button, get_tree().quit() in tests): the
## root frees its children last first, so this autoload (the first) goes after the scene's nodes.
## Then the stopped cockpit synth's generators can go too, once the audio thread is done with them
## (CockpitAudio._retired: an access violation on the audio thread at exit otherwise).
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		CockpitAudio.release_retired(true)
		for c in _at_quit:
			c.call()
		_at_quit.clear()


## Something to let go of at the very end, after the last scene: nodes a script holds OUT of the tree for the whole run
## (the pilot figures built ahead: Set4Figure, Set4Pilot). Nothing else frees those, and a release build's renderer then
## trips over their meshes as it shuts down and corrupts its memory: every run that had loaded a mission ended in a
## crash after its clean quit (0xC0000374, 2026-12-12; a debug build doesn't show it). The first asker adds itself.
func at_quit(c: Callable) -> void:
	if not c in _at_quit:
		_at_quit.append(c)


## The watchdog's thread: has the main thread run a frame lately? (Only the clock, a file of its own and print.)
func _watchdog() -> void:
	# (The graphics driver's version, asked for here: a card the registry doesn't list is looked up the slow way, seconds.)
	_note_driver.call_deferred(" ".join(OS.get_video_adapter_driver_info()))
	var since := ""
	var where := ""
	var noted := 0
	while not _watch_stop:
		OS.delay_msec(500)
		var gap := int((Time.get_ticks_msec() - _beat_ms) / 1000.0)
		if gap >= FREEZE_S:
			if since == "":
				since = Time.get_time_string_from_system()
				where = FRAME_PHASES[clampi(frame_phase, 0, FRAME_PHASES.size() - 1)] + _where_more()
			if gap >= noted + 2:
				noted = gap
				var f := FileAccess.open(_frozen_path, FileAccess.WRITE)
				if f:
					f.store_string("%s\n%d\n%s\n" % [since, gap, where])
					f.close()
		elif since != "":
			print("STALL the main thread stopped for %d s from %s in %s, then carried on" % [noted, since, where])
			DirAccess.remove_absolute(_frozen_path)
			since = ""
			noted = 0


## (the watchdog's thread, a freeze just found) The step the mission's frame was in, and the render thread's state.
## try_lock: never wait on a main thread that stopped holding the mutex.
func _where_more() -> String:
	var out := ""
	var st := _step
	if st > 0 and (frame_phase == 1 or frame_phase == 3) and _mutex.try_lock():  # (in the scripts: after them it's stale)
		if st < _step_names.size():
			out += (", main.gd past its \"%s\" part" if _step_past else ", %s") % _step_names[st]
		_mutex.unlock()
	elif st == 0 and frame_phase == 3 and _marked:
		out += ", before the scene's own nodes (an autoload, or code that waited for the next frame)"
	if RenderThread.separate and _rq > 0:
		var behind := _rq - _rdone
		var idle_s := (Time.get_ticks_msec() - _rdone_ms) / 1000.0
		if _render_answers():
			out += "; the render thread still answers (so the stop is in the game's own code)"
		else:
			out += "; the render thread is stuck%s, nothing done for %.0f s (waiting on the graphics card or its driver)" % [
				" %d frame%s behind" % [behind, "" if behind == 1 else "s"] if behind > 0 else " in the last frame's picture", idle_s]
	return out


## (the watchdog's thread, a freeze just found) Does the render thread still take calls?
func _render_answers() -> bool:
	var was := _probe
	RenderingServer.call_on_render_thread(func() -> void: _probe += 1)
	var t0 := Time.get_ticks_msec()
	while _probe == was and not _watch_stop and Time.get_ticks_msec() - t0 < PROBE_MS:
		OS.delay_msec(20)
	return _probe != was


## (_FrameTail, the frame's scripts done) One beat queued to the render thread.
func _queue_beat() -> void:
	if RenderThread.separate:
		_rq += 1
		RenderingServer.call_on_render_thread(_rbeat)


## (the render thread) Its beat: how far it has got through the frames the main thread sent.
func _render_beat() -> void:
	_rdone += 1
	_rdone_ms = Time.get_ticks_msec()


## Where the mission's frame is (main.gd's timed parts, the first frame's warm-up): named in a freeze's "Stopped in".
## Cheap enough for every frame: a dictionary look-up and an int write (a name's first use takes the mutex once).
func note_step(name: String) -> void:
	_step_past = false
	_step = _step_id(name)


## (main_prof.gd's _prof, each timed part of main.gd's frame as it ends) Named as "main.gd past its "<key>" part".
func note_past(key: String) -> void:
	_step_past = true
	_step = _step_id(key)


func _step_id(name: String) -> int:
	var id: int = _step_ids.get(name, 0)
	if id == 0:
		_mutex.lock()
		_step_names.append(name)
		id = _step_names.size() - 1
		_mutex.unlock()
		_step_ids[name] = id
	return id


func _note_driver(text: String) -> void:
	if _watch_stop:
		return  # (already quitting: the lock is gone, and writing it again would look like a crash)
	_lock["driver"] = text
	_write_lock()


## (a thread of its own, once) Was this session run as administrator, and can the game's own folder (beside the exe) be
## written to? "yes" / "no", or "unknown" when it can't be told (and on anything but Windows).
func _ask_standing() -> void:
	var admin := "unknown"
	var writable := "unknown"
	if OS.get_name() == "Windows":
		if OS.has_feature("template"):  # (from source: nothing written in the project)
			var probe := OS.get_executable_path().get_base_dir().path_join("write_test_%d.tmp" % OS.get_process_id())
			writable = "yes" if BugNote._writable(probe) else "no"
		admin = _admin_answer()
	_note_standing.call_deferred(admin, writable)


## `whoami /groups`: the process's integrity level by its SID (no localised words), high or system = administrator.
func _admin_answer() -> String:
	var exe := OS.get_environment("SystemRoot").path_join("System32/whoami.exe")  # (Windows' own, not the PATH's)
	if not FileAccess.file_exists(exe):
		return "unknown"
	var p := OS.execute_with_pipe(exe, ["/groups", "/fo", "csv", "/nh"], false)  # (no console window, never blocks)
	if p.is_empty():
		return "unknown"
	var io: FileAccess = p["stdio"]
	var pid: int = p["pid"]
	var got := PackedByteArray()
	var until := Time.get_ticks_msec() + ADMIN_WAIT_MS
	while true:
		var running := OS.is_process_running(pid)  # (asked first: all it wrote before ending is read below)
		var part := io.get_buffer(4096)
		got.append_array(part)
		if not part.is_empty():
			continue
		if not running:
			break
		if _watch_stop or Time.get_ticks_msec() > until:
			OS.kill(pid)
			return "unknown"
		OS.delay_msec(20)
	var text := got.get_string_from_ascii()
	if text.contains("S-1-16-12288") or text.contains("S-1-16-16384"):
		return "yes"
	return "no" if text.contains("S-1-16-") else "unknown"


func _note_standing(admin: String, writable: String) -> void:
	if _watch_stop:
		return  # (as _note_driver)
	_lock["admin"] = admin
	_lock["folder_writable"] = writable
	_write_lock()


func _process(dt: float) -> void:
	_beat_ms = Time.get_ticks_msec()
	if _new_errors > 0:
		_mutex.lock()
		error_count += _new_errors
		_new_errors = 0
		_mutex.unlock()
		_badge.text = "! %d" % error_count
		_badge.visible = true
		errors_changed.emit(error_count)
	_flush_t += dt
	if _flush_t >= 1.0:
		_flush_t = 0.0
		if get_tree().paused:  # (main.gd's every-frame flush is paused with the mission: SETTINGS / GRAPHICS lines on the pause menu were held, then lost in a freeze, NDIV-1V / 27 2026-12-18)
			LogBatch.flush()
		_flush_async()
	if _toast_t > 0.0:
		_toast_t -= dt
		_toast.modulate.a = clampf(_toast_t, 0.0, 1.0)
		_toast.visible = _toast_t > 0.0
	if _freeze_render >= 0.0:
		_freeze_render -= dt
		if _freeze_render < 0.0:
			LogBatch.out("TEST freeze: the render thread stops for 60 s, and a script waits on it")
			LogBatch.flush()
			RenderingServer.call_on_render_thread(func() -> void: OS.delay_msec(60000))
			RenderingServer.force_sync()
	if _crash_after >= 0.0 or _bug_after >= 0.0 or _freeze_after >= 0.0 or _fault_after >= 0.0:
		_scene_t += dt
		if _fault_after >= 0.0 and _scene_t >= _fault_after:
			LogBatch.out("TEST crash: a real one, for Windows to write down")
			_flush_errors()
			OS.crash("TEST crash (--crashtest-fault)")
		var in_mission := get_tree().current_scene != null and get_tree().current_scene.scene_file_path.ends_with("main.tscn")
		if _crash_after >= 0.0 and in_mission and _scene_t >= _crash_after:
			LogBatch.out("TEST crash: killing this process now (no clean quit)")
			_flush_errors()
			OS.kill(OS.get_process_id())
		if _freeze_after >= 0.0 and in_mission and _scene_t >= _freeze_after:
			LogBatch.out("TEST freeze: the main thread stops here for good")
			LogBatch.flush()
			_flush_errors()
			note_step("a test freeze (--crashtest-freeze)")  # (the report's "Stopped in" names it: the step marks checked)
			while true:
				OS.delay_msec(200)
		if _bug_after >= 0.0 and in_mission and _scene_t >= _bug_after - 0.5 and not _tab_sent:
			_tab_sent = true  # open the F1 controls card first, so the screenshot shows the version on it
			if "--errortest" in OS.get_cmdline_user_args():
				push_error("TEST error (--errortest): the amber counter should show it")
			for down in [true, false]:
				var ev := InputEventKey.new()
				ev.physical_keycode = KEY_F1
				ev.keycode = KEY_F1
				ev.pressed = down
				Input.parse_input_event(ev)
		if _bug_after >= 0.0 and in_mission and _scene_t >= _bug_after:
			_bug_after = -1.0
			LogBatch.out("TEST bug report: %s" % bug_report())


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F8:
		bug_report()
		get_viewport().set_input_as_handled()


# --- capture (any thread) ---

## Never let this text (a token, a password) reach a log or a report: it becomes "***".
func add_secret(s: String) -> void:
	if s.length() < 3:
		return
	_mutex.lock()
	if not s in _secrets:
		_secrets.append(s)
	_mutex.unlock()


## `text` with every registered secret blanked out (BugNote's files).
func redact(text: String) -> String:
	_mutex.lock()
	text = _redact(text)
	_mutex.unlock()
	return text


## The last `n` lines of this session's log (BugNote's log_tail.txt): the session log file, else
## the in-memory ring.
func log_tail(n: int) -> String:
	_flush_errors()
	var first := _firsts_text()  # (within the n lines, on top)
	n = maxi(n - first.count("\n"), 1)
	var lines: Array = []
	if _log_path != "" and FileAccess.file_exists(_log_path):
		lines = Array(_tail(_log_path, n * 300).split("
"))
	if lines.size() < 2:
		_mutex.lock()
		lines = Array("\n".join(_lines).split("\n"))  # (an entry can hold several lines: split, or the cap misses them - the log file renamed under us by another copy starting, regress 2026-11-21: 494 of 400)
		_mutex.unlock()
	if lines.size() > n:
		lines = lines.slice(lines.size() - n)
	return first + "
".join(lines) + "
"


const UID_NOISE := ", invalid UID: 'uid://"


## This session's first errors, the engine's own lines and the last graphics changes ("": none).
func _firsts_text() -> String:
	_mutex.lock()
	var out := _firsts.text()
	_mutex.unlock()
	return out


## A log without those warnings (two lines each).
func _quiet(text: String) -> String:
	if not text.contains(UID_NOISE):
		return text
	var out := PackedStringArray()
	var skip := false  # (the "at:" line after one)
	for l in text.split("\n"):
		if l.contains(UID_NOISE):
			skip = true
			continue
		if not (skip and l.strip_edges().begins_with("at: ResourceLoader")):
			out.append(l)
		skip = false
	return "\n".join(out)


## (Call with the mutex held.)
func _redact(text: String) -> String:
	for s in _secrets:
		text = text.replace(s, "***")
	return text


func _capture(text: String, is_error: bool) -> void:
	if not is_error and text.contains(UID_NOISE):
		return  # (harmless, and up to 160 of them pushed the useful lines out of the players' reports: 2026-12-17; Godot's own log has them)
	_mutex.lock()
	text = _redact(text)
	var own := false  # (the engine's own line: kept whatever the flood)
	if is_error or text.contains("NDIV: "):
		var first := text.get_slice("\n", 0)
		own = first.contains("NDIV: ") and _firsts.engine(first)
		if is_error and not own:
			_firsts.error(first, text.get_slice("\n", 1))
		if damaged_file == "" and first.contains(DAMAGED):
			damaged_file = first.get_slice("\"", 1)
	_errors.append(text)
	if _errors.size() > RING:
		_errors.pop_front()
	_pending.append(text)
	if _pending.size() > RING:
		_pending.pop_front()
	if own:
		_pending_own.append(text)
	_lines.append(text)
	if _lines.size() > LOG_RING:
		_lines.pop_front()
	if _pending_lines.size() < 4000 or own:  # (capped as _capture_line: an error flood while the main thread is stuck mustn't eat the memory)
		_pending_lines.append(text)
	if is_error:
		_new_errors += 1
	_mutex.unlock()


## A crash report's session couldn't read one of the game's files: read it again, and _capture hears if it still can't be.
func _reread_damaged(txt: String) -> void:
	if txt.contains(DAMAGED):
		FileAccess.open(txt.get_slice(DAMAGED, 1).get_slice("\"", 0), FileAccess.READ)


func note_damaged(path: String) -> void:
	_mutex.lock()
	if damaged_file == "":
		damaged_file = path
	_mutex.unlock()


func _capture_line(message: String) -> void:
	_mutex.lock()
	message = _redact(message)
	if message.contains("NDIV: ") or message.contains(_Firsts.GFX_MARK):
		for l in message.split("\n"):
			if l.begins_with("NDIV: "):
				_firsts.engine(l)
			elif l.begins_with(_Firsts.GFX_MARK):
				_firsts.change("%s %s" % [Time.get_time_string_from_system(), l])
	_lines.append(message.trim_suffix("\n"))
	if _lines.size() > LOG_RING:
		_lines.pop_front()
	if _pending_lines.size() < 4000:
		_pending_lines.append(message.trim_suffix("\n"))
	_mutex.unlock()


## New captured errors go to this session's errors file, and new log lines to its session log
## (Godot's own user://logs is shared and rotated by every copy of the game that starts, so a
## crash report can't rely on it alone): at most once a second, and only when there's news.
func _flush_errors() -> void:
	_queue_pending()
	_write_queue()


## The once-a-second flush (_process): the file appends happen on the writer thread (an open + append can stall on Windows:
## antivirus, a busy disk; 20 ms of one windowed frame, 2026-12-21). The paths that need the lines on disk NOW (a crash
## about to be forced, a report, the exit) call _flush_errors, which writes them itself and waits for the worker.
func _flush_async() -> void:
	if _queue_pending():
		_wsem.post()


## Moves the new lines into the write queue (true: something was queued). Taken and queued under one lock: the order kept.
func _queue_pending() -> bool:
	_mutex.lock()
	if _pending.is_empty() and _pending_lines.is_empty():
		_mutex.unlock()
		return false
	for t in _pending_own:
		_pending.erase(t)
	_wq.append([_pending_lines, _pending_own + _pending])
	_pending_own = []
	_pending = []
	_pending_lines = []
	_mutex.unlock()
	return true


## (the writer thread) Waits for work, writes it.
func _writer() -> void:
	while true:
		_wsem.wait()
		_write_queue()
		if _wstop:
			return


## Writes every queued batch, oldest first. _wmutex: one writer at a time, so a synchronous flush on the main thread
## waits for the worker's batch in hand and then writes the rest itself.
func _write_queue() -> void:
	_wmutex.lock()
	while true:
		_mutex.lock()
		var work := _wq
		_wq = []
		_mutex.unlock()
		if work.is_empty():
			break
		for w in work:
			_write_batch(w[0], w[1])
	_wmutex.unlock()


func _write_batch(lines: Array, batch: Array) -> void:
	if not lines.is_empty() and _log_path != "":
		var lf := FileAccess.open(_log_path, FileAccess.READ_WRITE if FileAccess.file_exists(_log_path) else FileAccess.WRITE)
		if lf:
			lf.seek_end()
			lf.store_string("\n".join(lines) + "\n")
	if batch.is_empty() or _errors_path == "":
		return
	var fresh := not FileAccess.file_exists(_errors_path)
	var f := FileAccess.open(_errors_path, FileAccess.WRITE if fresh else FileAccess.READ_WRITE)
	if f:
		f.seek_end()
		if fresh:
			f.store_string("Version: %s\nStarted: %s\n\n" % [Version.full(), _lock.get("started", "?")])
		f.store_string("\n".join(batch) + "\n")


func captured_errors() -> Array[String]:
	_mutex.lock()
	var out := _errors.duplicate()
	_mutex.unlock()
	return out


# --- the session lock ---

func _on_scene_changed() -> void:
	_scene_t = 0.0
	_lock["doing"] = ""
	note_state()
	_mark_scene()


## The base's nodes named for a freeze's report (frame_marks.gd).
func _mark_scene() -> void:
	_marked = false
	var cs := get_tree().current_scene
	if cs != null and cs.scene_file_path.ends_with("chibi_lobby.tscn"):  # (a mission's: main.gd, once it's built)
		preload("res://scripts/frame_marks.gd").base(cs)


## Refreshes the lock's scene / mission / network / pilot (scene changes call it; cheap).
func note_state() -> void:
	var cs := get_tree().current_scene
	_lock["scene"] = cs.scene_file_path if cs else ""
	_lock["mission"] = String(Game.mission_id) if _lock["scene"].ends_with("main.tscn") else ""
	_lock["net"] = "%s (%d pilots)" % [Net.role, Net.roster.size()] if Net.online() else "solo"
	_lock["pilot"] = String(Pilots.me.get("name", ""))
	_lock["updated"] = Time.get_datetime_string_from_system(false, true)
	_write_lock()


## Where a mission's load has got to (LoadingScreen.step; "" = not loading), and the log so far, on disk at once: a
## game that dies while loading says in which step in its crash report (2026-12-12: 0.7.0's first crash reports
## stopped before the load, its lines still held in memory).
func note_load(stage: String) -> void:
	LogBatch.flush()
	if _lock.get("load", "") == stage or _lock_path == "":
		return
	_lock["load"] = stage
	_lock["updated"] = Time.get_datetime_string_from_system(false, true)
	_write_lock()
	_flush_errors()


## What was picked on the way out of a scene: a mission, the base, closing the game ("" once the next scene is up). On
## disk at once: a game that dies between two scenes says which in its crash report (2026-12-13: one died on the main
## menu, and its report couldn't tell quitting from starting the next mission). A caller on another thread than the
## main one is marked: scripts carrying on in the render thread crashed loads (tools/engine/README.md).
func note_doing(what: String) -> void:
	if _lock_path == "":
		return
	if OS.get_thread_caller_id() != OS.get_main_thread_id():
		what += " (on the wrong thread)"
	LogBatch.flush()
	_lock["doing"] = what
	_lock["updated"] = Time.get_datetime_string_from_system(false, true)
	_write_lock()
	_flush_errors()
	if _crash_doing != "" and what.contains(_crash_doing):
		OS.kill(OS.get_process_id())


## An AUTO-CONFIGURE GRAPHICS test: its pass, settings and phase ("": none), kept across the scene changes that clear
## "doing" (AutoConfig.note; 0.7.11's reports from inside a test couldn't say which pass, or at what settings).
func note_test(what: String) -> void:
	if _lock_path == "" or _watch_stop or String(_lock.get("test", "")) == what:  # (quitting: as _note_driver)
		return
	LogBatch.flush()
	_lock["test"] = what
	_lock["updated"] = Time.get_datetime_string_from_system(false, true)
	_write_lock()


func _write_lock() -> void:
	var mem := OS.get_memory_info()
	_lock["ram"] = int(mem.get("physical", 0))
	_lock["ram_free"] = int(mem.get("free", 0))
	_lock["video_mb"] = int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0)
	var gfx := _gfx_text()
	if gfx != "":
		_lock["gfx"] = gfx
	if _render_pick != "":
		_lock["render_pick"] = _render_pick
	var f := FileAccess.open(_lock_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_lock, "\t"))


## --crashtest-renderer-fail: a session on `on` that froze, left for _check_previous (the test folder only; no such process).
func _fake_failed_session(on: String) -> void:
	var sid := "%s_%d" % [_stamp(), 3999996]
	var f := FileAccess.open(dir.path_join("session_%s.lock" % sid), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"session": sid, "pid": 3999996, "version": Version.full(), "started_unix": Time.get_unix_time_from_system(),
			"renderer": "forward_plus (%s), API (a test)" % on, "scene": "res://main.tscn", "doing": "", "watch": true}, "\t"))
		f.close()
	f = FileAccess.open(dir.path_join("session_%s.frozen" % sid), FileAccess.WRITE)
	if f:
		f.store_string("%s\n30\n" % Time.get_time_string_from_system())
		f.close()
	if on == "vulkan":  # (this run's own override copy: the game's switch to VULKAN, so a freeze on it switches back)
		RenderApi.choose("vulkan", RenderFallback.WHY_TO_VULKAN + " (--crashtest-renderer-fail)")
	LogBatch.out("TEST a session that froze on %s, faked: %s" % [on, sid])

## The renderer setting's record of this start (RenderFallback, once at startup): kept in the lock, written with it from
## then on. Said before the lock is made (from _check_previous's turn), it goes in with the first write.
func note_render_pick(text: String) -> void:
	_render_pick = text
	if _lock_path != "":
		_write_lock()


## Locks left by processes that are gone: those sessions crashed or were killed.
func _check_previous() -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	var waiting := dir.path_join(UNOFFERED)
	if FileAccess.file_exists(waiting):
		for fn in FileAccess.get_file_as_string(waiting).split("\n", false):
			var p := dir.path_join(fn.strip_edges())
			if p.get_file().begins_with("report_") and FileAccess.file_exists(p) and not p in crash_reports:  # (not one since pruned, or deleted on the LOGS page)
				crash_reports.append(p)
	for fn in d.get_files():
		if not (fn.begins_with("session_") and fn.ends_with(".lock")):
			continue
		var path := dir.path_join(fn)
		# (An empty or half-written lock: a session killed before it wrote one, or another copy
		# starting this instant. JSON.parse, not parse_string: no "Parse JSON failed" in the log.)
		var raw := FileAccess.get_file_as_string(path)
		var info = null
		var js := JSON.new()
		if raw.strip_edges() != "" and js.parse(raw) == OK:
			info = js.data
		if not info is Dictionary:
			var sid0 := fn.trim_prefix("session_").trim_suffix(".lock")
			info = {"session": sid0, "pid": int(sid0.get_slice("_", sid0.get_slice_count("_") - 1))}  # (session ids end in the pid)
		var pid := int(info.get("pid", 0))
		if pid > 0 and pid != OS.get_process_id() and _pid_alive(pid):
			continue  # another copy of the game, still running
		var sid := String(info.get("session", ""))
		var errs_path := dir.path_join("session_%s.errors" % sid)
		var errs := FileAccess.get_file_as_string(errs_path) if FileAccess.file_exists(errs_path) else ""
		var txt := "TSF PROTOTYPE  -  CRASH REPORT\n"
		txt += "The session below did not shut down cleanly: the game crashed, froze and was killed, or was force-closed.\n\n"
		txt += "Version: %s\n" % info.get("version", "?")
		txt += "Mods: %s\n" % info.get("mods", "none")
		txt += "Session: %s\nStarted: %s\nLast update: %s\n" % [sid, info.get("started", "?"), info.get("updated", info.get("started", "?"))]
		txt += "Last scene: %s\nMission: %s\nNetwork: %s\nPilot: %s\n" % [info.get("scene", "?"), info.get("mission", ""), info.get("net", "?"), info.get("pilot", "")]
		var doing := String(info.get("doing", ""))
		if doing == "" and info.has("doing") and String(info.get("scene", "")).ends_with("menu.tscn"):
			doing = "on the main menu, nothing picked yet"
		if doing != "":
			txt += "Was doing: %s\n" % doing
		if String(info.get("test", "")) != "":
			txt += "Graphics test: %s\n" % info["test"]
		if String(info.get("load", "")) != "":
			txt += "Died while loading: %s\n" % info["load"]
		var frozen_path := dir.path_join("session_%s.frozen" % sid)
		var froze := ""  # (for RenderFallback: only a renderer failure switches the renderer)
		if FileAccess.file_exists(frozen_path):
			var fr := FileAccess.get_file_as_string(frozen_path).split("\n")
			if fr.size() > 1 and fr[0] != "" and fr[1] != "":
				txt += "Froze: yes. The game stopped responding at %s and was still stopped %s s later, when it ended (a freeze, then killed or closed; not an instant crash).\n" % [fr[0], fr[1]]
				froze = "froze at %s, still stopped %s s later" % [fr[0], fr[1]]
				if fr.size() > 2 and fr[2] != "":
					txt += "Stopped in: %s\n" % fr[2]
			else:  # (the file's there but empty: 73f405cf, 2026-12-17)
				txt += "Froze: yes. The game had stopped responding for %d s or more when it ended. The exact time wasn't saved (a full disk, or the PC went off).\n" % FREEZE_S
				froze = "froze (%d s or more)" % FREEZE_S
		elif info.get("watch", false):
			txt += "Froze: no. Frames were still running within %d s of the end (a crash or a kill, not a freeze).\n" % FREEZE_S
		var exe := String(info.get("exe", OS.get_executable_path().get_file()))
		var record := _redact(_windows_record(pid, exe, FileAccess.get_modified_time(path)))
		if record.begins_with("0x"):  # (a crash stops the frames too, till Windows has written it up: 20261227_045817 read as a freeze)
			txt = txt.replace("(a freeze, then killed or closed; not an instant crash)", "(Windows recorded a crash, below: the stop may only be the crash being written up)")
		txt += "Windows' crash record: %s\n" % record
		txt += "Windows' hang record: %s\n" % _redact(_windows_hangs(pid, exe, int(float(info.get("started_unix", 0.0))), FileAccess.get_modified_time(path)))
		txt += "\n" + _system_text(info)
		var own := dir.path_join("session_%s.log" % sid)
		var lg := _find_log(sid, float(info.get("started_unix", 0.0)))
		var firsts := _Firsts.new()
		var until := Time.get_ticks_msec() + FIRSTS_MS
		for p in [own, lg]:  # (Godot's log too: a stopped main thread never writes its last lines to ours)
			if p != "" and FileAccess.file_exists(p):
				firsts.read(p, until)
		var first := _redact(firsts.text())
		if first != "":
			txt += "\n" + first
		var own_tail := _tail(own, 24000) if FileAccess.file_exists(own) else ""
		if _error_share(own_tail) > 0.6:
			var before := _game_lines(own, 60)
			if before != "":
				txt += "\n--- The last game lines, errors left out (an error flood filled the session log tail below) ---\n%s\n" % before
		txt += "\n--- Captured errors ---\n" + (errs if errs != "" else "(none captured)\n")
		if FileAccess.file_exists(own):
			txt += "\n--- Session log tail ---\n%s\n" % own_tail
		if lg != "":  # Godot's own log can also hold an engine crash backtrace
			txt += "\n--- Godot log tail (%s) ---\n%s\n" % [lg.get_file(), _redact(_quiet(_tail(lg, 48000)).right(12000))]  # (redacted like the session log: the engine could have printed anything)
		elif not FileAccess.file_exists(own):
			txt += "\n--- Log ---\n(not found)\n"
		gpu_lost = gpu_lost or GPU_LOST.any(func(t): return txt.contains(t))
		_reread_damaged(txt)
		var out := dir.path_join("report_%s.txt" % _stamp())
		var n := 1
		while FileAccess.file_exists(out):
			n += 1
			out = dir.path_join("report_%s_%d.txt" % [_stamp(), n])
		var f := FileAccess.open(out, FileAccess.WRITE)
		if f:
			f.store_string(txt)
			f.close()
			crash_report = out
			crash_reports.append(out)
			_save_unoffered()  # (at once: this start may die before its menu too)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		for extra in [errs_path, own, frozen_path]:
			if FileAccess.file_exists(extra):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(extra))
		LogBatch.out("CRASH previous session %s ended uncleanly: report %s" % [sid, out])
		RenderFallback.after_crash(info, {"froze": froze, "record": record.get_slice(" at +", 0) if record.begins_with("0x") else "",
			"card_lost": RenderFallback.card_lost(txt), "watch": info.get("watch", false)})  # (a renderer failure on DIRECTX 12: VULKAN from the next start; on the game's VULKAN: back, once)


func _save_unoffered() -> void:
	var f := FileAccess.open(dir.path_join(UNOFFERED), FileAccess.WRITE)
	if f:
		f.store_string("\n".join(PackedStringArray(crash_reports.map(func(p: String) -> String: return p.get_file()))) + "\n")


## The main menu has offered crash_reports (BugSend: its SEND REPORT, or put by for its unsent reports' line): the next start
## doesn't offer them again, whatever the player did.
func offered() -> void:
	var p := ProjectSettings.globalize_path(dir.path_join(UNOFFERED))
	if FileAccess.file_exists(p):
		DirAccess.remove_absolute(p)


## Running from a temporary folder: opened inside its .zip (WinRAR and 7-Zip unpack it to one, for that run only). Godot's
## override.cfg, where RENDERER and RENDER THREAD are kept, goes with it. (The exported game only.)
func in_temp_folder() -> bool:
	return OS.has_feature("template") and is_temp_path(OS.get_executable_path(), OS.get_temp_dir())


## Running on OpenGL, Godot's Compatibility renderer, not DIRECTX 12 or VULKAN. The engine switches to it by itself when
## the card can start neither (rendering_device/fallback_to_opengl3, on by default), whatever RENDERER says: a GeForce
## GTX 550 Ti (Fermi: no Vulkan, no DirectX 12 shader model 6) and an Intel HD 4600 (Haswell: no Vulkan on Windows) did,
## Sentry NDIV-1Y / NDIV-Q. The game's 3D is made for Forward+ and isn't drawn right on it (NDIV-Q: the world black, the
## HUD fine), so the main menu says so (NOTICE_OPENGL). --rendering-method gl_compatibility shows it on any PC.
func on_opengl() -> bool:
	return DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_method() == "gl_compatibility"


static func is_temp_path(exe: String, temp: String) -> bool:
	var e := exe.replace("\\", "/").to_lower()
	var t := temp.replace("\\", "/").to_lower().trim_suffix("/")
	return (t != "" and e.begins_with(t + "/")) or e.contains("/appdata/local/temp/") or e.contains("/rar$ex")


## Is another copy of the game still running as this process? (OS.is_process_running only
## knows processes this one started.) Startup only, once per leftover lock.
func _pid_alive(pid: int) -> bool:
	match OS.get_name():
		"Windows":
			var out := []
			if OS.execute("tasklist", ["/FI", "PID eq %d" % pid, "/NH", "/FO", "CSV"], out) != 0 or out.is_empty():
				return false
			var line := String(out[0]).strip_edges()
			if not line.contains("\"%d\"" % pid):
				return false
			var image := line.get_slice(",", 0).replace("\"", "").to_lower()
			return image == OS.get_executable_path().get_file().to_lower() or image.contains("godot")  # not a reused PID
		"macOS":
			return OS.execute("ps", ["-p", str(pid)], []) == 0
		_:
			return DirAccess.dir_exists_absolute("/proc/%d" % pid)


const FAULTS := {"c0000005": "access violation", "c0000006": "couldn't read from the disk", "c000001d": "illegal instruction",
	"c0000094": "division by zero", "c00000fd": "stack overflow", "c0000374": "heap corruption", "c0000409": "fast fail",
	"80000003": "breakpoint", "e06d7363": "C++ exception"}


## What Windows wrote down when that process crashed (Application log, "Application Error", event 1000): the error, the
## file it was in and when. Killed from Task Manager, or the PC went off: nothing there, and the report says so. The lock
## was last written at `since`, so the crash is among the first after it. (The players' build has no crash handler of its
## own, so Windows hears of it; a debug build's handler keeps it. Not from a game started by Git Bash or Node: their
## children are told not to bother Windows with crashes, 2026-12-17, so test with the launcher's default error mode.) Startup only, once per leftover lock: 0.06 s on a full log.
func _windows_record(pid: int, exe: String, since: int) -> String:
	if OS.get_name() != "Windows":
		return "not available on %s" % OS.get_name()
	if FileAccess.file_exists(OS.get_environment("SystemRoot").path_join("system32/winecfg.exe")):
		return "not available (running under Wine or Proton)"
	var out := []
	var q := "*[System[Provider[@Name='Application Error'] and (EventID=1000) and TimeCreated[@SystemTime>='%s.000Z']]]" % Time.get_datetime_string_from_unix_time(since - 5)
	if OS.execute("wevtutil", ["qe", "Application", "/q:" + q, "/f:xml", "/c:50"], out) != 0 or out.is_empty():
		return "couldn't be read"
	return _pick_record(String(out[0]), pid, exe)


## wevtutil's XML -> the line for the report. The fields go by their order: Windows 10 doesn't name them.
func _pick_record(xml: String, pid: int, exe: String) -> String:
	var rx := RegEx.create_from_string("<Data(?: [^>]*)?(?:/>|>([^<]*)</Data>)")
	for ev in xml.split("</Event>", false):
		var d: Array[String] = []
		for m in rx.search_all(ev):
			d.append(m.get_string(1).xml_unescape().strip_edges())
		# (the program, its version, its date, the file, its version, its date, the error, where in the file, the process)
		if d.size() < 9 or d[8].hex_to_int() != pid or d[0].to_lower() != exe.to_lower():
			continue
		var code := d[6].to_lower().trim_prefix("0x")
		var at := ev.get_slice("SystemTime=", 1).substr(1, 19)  # (UTC)
		var local := Time.get_unix_time_from_datetime_string(at) + int(Time.get_time_zone_from_system().get("bias", 0)) * 60
		var offset := d[7].trim_prefix("0x").lstrip("0").to_upper()
		return "%s%s in %s %s at +0x%s, %s" % ["0x" + code.to_upper(), (" (%s)" % FAULTS[code]) if FAULTS.has(code) else "", d[3].get_file(), d[4],
			offset if offset != "" else "0", Time.get_datetime_string_from_unix_time(local, true)]
	if OS.is_debug_build():
		return "none (a debug build catches its own crashes: look for its backtrace in the log below)"
	return "none (Windows logged no crash: the game may have been closed from Task Manager, or the PC went off)"


## What Windows wrote down while that session ran (0.7.9, NDIV-28: an Intel UHD 630's DIRECTX 12 "device removed" mid-mission,
## and no record of why): the graphics driver stopping and being restarted (System log, "Display", event 4101: Windows'
## two-second GPU timeout), and Windows closing the game as not responding (Application log, "Application Hang", event
## 1002: the player answered "close the program"). Between the session's start and a few minutes after its lock's last
## write. Startup only, once per leftover lock.
func _windows_hangs(pid: int, exe: String, started: int, since: int) -> String:
	if OS.get_name() != "Windows" or started <= 0:
		return "not available"
	if FileAccess.file_exists(OS.get_environment("SystemRoot").path_join("system32/winecfg.exe")):
		return "not available (running under Wine or Proton)"
	var span := "TimeCreated[@SystemTime>='%s.000Z' and @SystemTime<='%s.000Z']" % [Time.get_datetime_string_from_unix_time(started - 5), Time.get_datetime_string_from_unix_time(since + 300)]
	var drv := []
	var hang := []
	var ok_d := OS.execute("wevtutil", ["qe", "System", "/q:*[System[Provider[@Name='Display'] and (EventID=4101) and %s]]" % span, "/f:xml", "/c:20"], drv) == 0
	var ok_h := OS.execute("wevtutil", ["qe", "Application", "/q:*[System[Provider[@Name='Application Hang'] and (EventID=1002) and %s]]" % span, "/f:xml", "/c:20"], hang) == 0
	if not ok_d and not ok_h:
		return "couldn't be read"
	return _pick_hangs(String(drv[0]) if ok_d and not drv.is_empty() else "", String(hang[0]) if ok_h and not hang.is_empty() else "", pid, exe)


## wevtutil's XML (Display 4101s, Application Hang 1002s) -> the line for the report. 1002's fields by their order (Windows 10
## doesn't name them): the program, its version, the process (hex), its start, its end, its path.
func _pick_hangs(drv_xml: String, hang_xml: String, pid: int, exe: String) -> String:
	var rx := RegEx.create_from_string("<Data(?: [^>]*)?(?:/>|>([^<]*)</Data>)")
	var bias := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	var said := PackedStringArray()
	for ev in drv_xml.split("</Event>", false):
		if not ev.contains("SystemTime="):
			continue
		var at := Time.get_unix_time_from_datetime_string(ev.get_slice("SystemTime=", 1).substr(1, 19)) + bias
		var m := rx.search(ev)
		var drv_name := m.get_string(1).strip_edges() if m else ""
		said.append("the graphics driver%s stopped responding and was restarted at %s (Display 4101)" % [(" (%s)" % drv_name) if drv_name != "" else "", Time.get_time_string_from_unix_time(at)])
	for ev in hang_xml.split("</Event>", false):
		var d: Array[String] = []
		for m in rx.search_all(ev):
			d.append(m.get_string(1).xml_unescape().strip_edges())
		if d.size() < 3 or d[2].hex_to_int() != pid or d[0].to_lower() != exe.to_lower():
			continue
		var at := Time.get_unix_time_from_datetime_string(ev.get_slice("SystemTime=", 1).substr(1, 19)) + bias
		said.append("Windows closed the game as not responding at %s (Application Hang 1002)" % Time.get_time_string_from_unix_time(at))
	return "; ".join(said) if not said.is_empty() else "none (no graphics driver restart, and Windows didn't close the game as not responding)"


const _ERROR_KINDS := [" ERROR: ", " WARNING: ", " SCRIPT ERROR: ", " SHADER ERROR: "]


## Is this session log line a captured error's first line ("12:34:56 ERROR: ...", _CrashLogger)?
static func _is_error_line(l: String) -> bool:
	return l.length() > 9 and l[2] == ":" and l[5] == ":" and _ERROR_KINDS.any(func(k): return l.substr(8).begins_with(k))


## The share of a session log's lines that are captured errors (their "at:" and backtrace lines too).
static func _error_share(text: String) -> float:
	var n := 0
	var errs := 0
	var inside := false
	for l in text.split("\n", false):
		n += 1
		if _is_error_line(l):
			inside = true
		elif not (inside and (l.begins_with(" ") or l.begins_with("\t"))):
			inside = false
		if inside:
			errs += 1
	return float(errs) / float(n) if n > 0 else 0.0


## A session log's last `n` lines that aren't captured errors (0.7.9: NDIV-28's and NDIV-2E's error floods, hundreds of
## renderer errors after the GPU was lost, filled the whole tail, and nothing showed what the mission was doing).
func _game_lines(path: String, n: int) -> String:
	var keep := PackedStringArray()
	var inside := false
	for l in _tail(path, 2000000).split("\n", false):
		if _is_error_line(l):
			inside = true
			continue
		if inside and (l.begins_with(" ") or l.begins_with("\t")):
			continue
		inside = false
		keep.append(l)
	return "\n".join(keep.slice(maxi(keep.size() - n, 0)))


## The Godot log (user://logs, rotated per launch) that has this session's SESSION line.
func _find_log(sid: String, started: float) -> String:
	var logs := "user://logs"
	var d := DirAccess.open(logs)
	if d == null:
		return ""
	var marker := ("SESSION " + sid).to_utf8_buffer()
	var cands: Array = []
	for fn in d.get_files():
		if not fn.ends_with(".log"):
			continue
		var p := logs.path_join(fn)
		var mt := FileAccess.get_modified_time(p)
		if started <= 0.0 or mt + 5 >= started:
			cands.append([mt, p])
	cands.sort()  # oldest first: the crashed session's log is the earliest one written after it began
	for c in cands:
		var f := FileAccess.open(c[1], FileAccess.READ)
		if f == null:
			continue
		var head := f.get_buffer(mini(f.get_length(), 65536))
		if _contains(head, marker):
			return c[1]
	return ""


func _contains(hay: PackedByteArray, needle: PackedByteArray) -> bool:
	return hay.get_string_from_utf8().contains(needle.get_string_from_utf8())


## The last `bytes` of a text file.
func _tail(path: String, bytes: int) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var n := f.get_length()
	f.seek(maxi(n - bytes, 0))
	var buf := f.get_buffer(n - f.get_position())
	var clean := PackedByteArray()  # (a log written by two copies at once can hold runs of zero bytes)
	for b in buf:
		if b != 0:
			clean.append(b)
	var s := clean.get_string_from_utf8()
	if n > bytes:
		s = "...\n" + s.substr(s.find("\n") + 1)
	return s


func _system_text(info: Dictionary) -> String:
	var driver := String(info.get("driver", "?"))
	var ram := "%.1f GB, %.1f GB free at the last update" % [float(info["ram"]) / 1073741824.0, float(info.get("ram_free", 0)) / 1073741824.0] if info.has("ram") else "?"
	if info.has("video_mb"):
		ram += "; video memory in use by the game %d MB" % int(info["video_mb"])
	var pick := ("Renderer pick: %s\n" % info["render_pick"]) if info.has("render_pick") else ""  # (builds before 0.7.9 had none)
	return "OS: %s\nRun as administrator: %s\nGame folder writable: %s\nCPU: %s\nMemory: %s\nGPU: %s\nGPU driver: %s\nRenderer: %s\n%sGraphics: %s\nGodot: %s\nScreen: %s   Window: %s\n" % [info.get("os", "?"),
		info.get("admin", "unknown"), info.get("folder_writable", "unknown"), info.get("cpu", "?"), ram, info.get("gpu", "?"),
		driver if driver != "" else "?", info.get("renderer", "?"), pick, info.get("gfx", "?"), info.get("godot", "?"), info.get("screen", "?"), info.get("window", "?")]


## The graphics settings in one line, for the crash report's "Graphics:" (0.7.9, NDIV-28: a report couldn't say what an
## Intel UHD 630 was running). "" before Game has read its settings.
func _gfx_text() -> String:
	if get_node_or_null("/root/Game") == null or Game.gfx_sel.is_empty():
		return ""
	var sel: Dictionary = Game.gfx_sel
	return "%s (RENDER RESOLUTION %s, ANTI-ALIASING %s, VIEW DISTANCE %s, MODEL DETAIL %s), RENDER THREAD %s, VSYNC %s, FPS CAP %s, PILOT COMMS %s" % [
		Game.quality.to_upper(), String(sel.get("res", "?")).to_upper(), String(sel.get("aa", "?")).to_upper(), String(sel.get("view", "?")).to_upper(),
		String(sel.get("models", "?")).to_upper(), String(sel.get("renderthread", "?")).to_upper(), String(sel.get("vsync", "?")).to_upper(),
		"OFF" if String(sel.get("fps_cap", "0")) == "0" else String(sel.get("fps_cap", "?")), Game.COMMS_NAMES[Game.pilot_comms]]


# --- F8 bug report ---

## Saves a bug report folder (report.txt + screenshot.png) and returns its path.
func bug_report() -> String:
	_flush_errors()
	note_state()
	var out := dir.path_join("bug_%s" % _stamp())
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var img := get_viewport().get_texture().get_image() if DisplayServer.get_name() != "headless" else null
	if img:
		img.save_png(out.path_join("screenshot.png"))
	var info := _lock.duplicate()
	info["window"] = "%dx%d" % [get_window().size.x, get_window().size.y]
	var txt := "TSF PROTOTYPE  -  BUG REPORT (F8)\n"
	txt += "Write what went wrong here (or tell the Developer):\n\n\n"
	txt += "Version: %s\nSession: %s\nSaved: %s\n" % [Version.full(), session_id, Time.get_datetime_string_from_system(false, true)]
	txt += "Mods: %s\n" % Mods.summary()
	txt += "\n--- Game state ---\n" + _game_state()
	txt += "\n" + _system_text(info)
	var first := _firsts_text()
	if first != "":
		txt += "\n" + first
	var errs := captured_errors()
	txt += "\n--- Captured errors this session (%d) ---\n%s\n" % [error_count, "\n".join(errs) if not errs.is_empty() else "(none)"]
	_mutex.lock()
	var lines := _lines.duplicate()
	_mutex.unlock()
	txt += "\n--- Recent log ---\n" + "\n".join(lines) + "\n"
	var f := FileAccess.open(out.path_join("report.txt"), FileAccess.WRITE)
	if f:
		f.store_string(txt)
	_show_toast("Bug report saved — see LOGS on the main menu")
	return out


func _game_state() -> String:
	var cs := get_tree().current_scene
	var s := "Scene: %s\n" % (cs.scene_file_path if cs else "?")
	if cs and cs.scene_file_path.ends_with("main.tscn"):
		s += "Mission: %s%s\n" % [Game.mission_id, "  (debug flight)" if Game.debug_flight else ""]
		var mt = cs.get("mission_t")
		if mt != null:
			s += "Mission time: %d:%02d\n" % [int(mt) / 60, int(mt) % 60]
		var p = Game.player
		if p != null and is_instance_valid(p):
			s += "Player: slot %s  pos %s  speed %.0f km/h  alive %s  phase %s\n" % [p.get("slot"), _v3(p.get("pos")),
				(p.get("vel") as Vector3).length() * 3.6 if p.get("vel") is Vector3 else 0.0, p.get("alive"), p.get("phase")]
			s += "Parts: %s\n" % str(p.get("parts"))
			s += "Propellant %.0f  heat %.0f  latched %s\n" % [float(p.get("propellant")), float(p.get("heat")), p.get("latched")]
		s += "Wing: %d mechs\n" % Game.wing.size()
	s += "Network: %s" % Net.role
	if Net.online():
		s += "  slot %d  %d pilots  ping %d ms" % [Net.my_slot, Net.roster.size(), roundi(Net.rtt_s() * 1000.0)]
	s += "\nPilot: %s\n" % (String(Pilots.me.get("name", "")) if Pilots.has_pilot() else "(none)")
	s += "Errors this session: %d\n" % error_count
	return s


func _v3(v) -> String:
	return "(%.0f, %.0f, %.0f)" % [v.x, v.y, v.z] if v is Vector3 else "?"


# --- the reports, for the menu's LOGS panel ---

## Newest first: [{path, kind: CRASH|BUG|ERRORS, time, version, title}]. A bug report's path
## is its folder.
func list_reports() -> Array:
	var out: Array = []
	var d := DirAccess.open(dir)
	if d == null:
		return out
	for fn in d.get_files():
		var kind := ""
		if fn.begins_with("report_") and fn.ends_with(".txt"):
			kind = "CRASH"
		elif fn.begins_with("errors_") and fn.ends_with(".txt"):
			kind = "ERRORS"
		if kind != "":
			out.append(_entry(dir.path_join(fn), kind, fn.get_basename().get_slice("_", 1) + "_" + fn.get_basename().get_slice("_", 2)))
	for dn in d.get_directories():
		if dn.begins_with("bug_"):
			out.append(_entry(dir.path_join(dn), "BUG", dn.substr(4)))
	out.sort_custom(func(a, b): return a["stamp"] > b["stamp"])
	return out


func _entry(path: String, kind: String, stamp: String) -> Dictionary:
	var ver := ""
	var txt := read_report(path)
	for l in txt.substr(0, 2000).split("\n"):
		if l.begins_with("Version: "):
			ver = l.substr(9)
			break
	if ver == "" and kind == "ERRORS":
		ver = "?"
	var t := stamp
	if stamp.length() >= 15:
		t = "%s-%s-%s %s:%s" % [stamp.substr(0, 4), stamp.substr(4, 2), stamp.substr(6, 2), stamp.substr(9, 2), stamp.substr(11, 2)]
	return {"path": path, "kind": kind, "stamp": stamp, "time": t, "version": ver}


func read_report(path: String) -> String:
	var p := path.path_join("report.txt") if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(path)) else path
	if not FileAccess.file_exists(p):
		return ""
	var txt := FileAccess.get_file_as_string(p)
	if path.get_file().begins_with("errors_") and not txt.begins_with("TSF"):
		txt = "TSF PROTOTYPE  -  ERRORS FROM A SESSION THAT QUIT NORMALLY\nSession: %s\n\n%s" % [path.get_file().get_basename().substr(7), txt]
	return txt


func delete_report(path: String) -> void:
	var g := ProjectSettings.globalize_path(path)
	if DirAccess.dir_exists_absolute(g):
		var d := DirAccess.open(path)
		if d:
			for fn in d.get_files():
				DirAccess.remove_absolute(g.path_join(fn))
	DirAccess.remove_absolute(g)
	crash_reports.erase(path)
	if path == crash_report:
		crash_report = ""


func folder_global() -> String:
	return ProjectSettings.globalize_path(dir)


## Keeps the newest KEEP of each kind.
## Test runs' saves (Pilots, Game's settings, CharMemory, DevFlags' test log): one folder per
## process, user://test_saves/<pid>/, so test runs going at the same time (several helpers, the
## two copies of a multiplayer test) never delete or overwrite each other's files. Removed when
## the process quits; folders left by killed runs are pruned after a few hours.
const TEST_SAVES := "user://test_saves"


static func test_path(file: String) -> String:
	var d := TEST_SAVES.path_join(str(OS.get_process_id()))
	if not FileAccess.file_exists(d.path_join("started")):
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(d))
		FileAccess.open(d.path_join("started"), FileAccess.WRITE)  # (dated: an empty folder would look abandoned to another run's prune)
	return d.path_join(file)


func _prune_test_saves() -> void:
	var root := ProjectSettings.globalize_path(TEST_SAVES)
	if not DirAccess.dir_exists_absolute(root):
		return
	var now := Time.get_unix_time_from_system()
	for sub in DirAccess.get_directories_at(root):
		var d := root.path_join(sub)
		var newest := 0
		for f in DirAccess.get_files_at(d):
			newest = maxi(newest, FileAccess.get_modified_time(d.path_join(f)))
		if newest > 0 and now - newest > 6 * 3600:  # (no file yet: a run just starting)
			_remove_dir(d)


static func _remove_dir(d: String) -> void:
	if not DirAccess.dir_exists_absolute(d):
		return
	for sub in DirAccess.get_directories_at(d):
		_remove_dir(d.path_join(sub))
	for f in DirAccess.get_files_at(d):
		DirAccess.remove_absolute(d.path_join(f))
	DirAccess.remove_absolute(d)


func _prune() -> void:
	var by_kind := {}
	for e in list_reports():
		var k: String = e["kind"]
		by_kind[k] = int(by_kind.get(k, 0)) + 1
		if by_kind[k] > KEEP:
			delete_report(e["path"])


# --- the overlay: error count and toasts ---

func _build_overlay() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 120
	add_child(_layer)
	_badge = Label.new()
	_badge.anchor_left = 1.0
	_badge.anchor_right = 1.0
	_badge.offset_left = -60
	_badge.offset_right = -6
	_badge.offset_top = 2
	_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_badge.add_theme_font_size_override("font_size", 13)
	_badge.add_theme_color_override("font_color", AMBER)
	_badge.add_theme_color_override("font_outline_color", Color.BLACK)
	_badge.add_theme_constant_override("outline_size", 4)
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge.tooltip_text = "Errors this session (see LOGS / BUG REPORTS on the main menu)"
	_badge.visible = false
	_layer.add_child(_badge)
	_toast = Label.new()
	_toast.anchor_left = 0.5
	_toast.anchor_right = 0.5
	_toast.anchor_top = 0.12
	_toast.anchor_bottom = 0.12
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_font_size_override("font_size", 18)
	_toast.add_theme_color_override("font_color", AMBER)
	_toast.add_theme_color_override("font_outline_color", Color.BLACK)
	_toast.add_theme_constant_override("outline_size", 6)
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.visible = false
	_layer.add_child(_toast)
	if Game.font:
		_badge.add_theme_font_override("font", Game.font)
		_toast.add_theme_font_override("font", Game.font)


func _show_toast(t: String) -> void:
	_toast.text = t
	_toast.visible = true
	_toast_t = 4.0


func _stamp() -> String:
	var d := Time.get_datetime_dict_from_system()
	return "%04d%02d%02d_%02d%02d%02d" % [d.year, d.month, d.day, d.hour, d.minute, d.second]
