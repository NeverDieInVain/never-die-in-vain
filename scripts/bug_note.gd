class_name BugNote
extends CanvasLayer
## BUG NOTE (Delete, anywhere: the menus, the lounge, a sortie; every build, exports included).
## The Developer (or a friend playing a release build) sees something odd mid-run: Delete grabs
## the frame and a snapshot of the game state at that instant, then opens a small window to type
## what happened. SAVE (or Ctrl+Enter) writes a folder and a zip of it; CANCEL (Esc) drops it.
##
## PLAYER-DEBUG.TXT: the one file to send after a test. Every saved note is APPENDED to it as a
## numbered entry (REPORT #N), with a SESSION header (version, build, OS, CPU, GPU + driver,
## screen, window, every graphics option, audio, input devices) once per launch. Each entry is
## plain readable text: the note, when / where, multiplayer, the player's machine (position,
## speed, mode, health per part, ammo per gun, propellant, heat, pintles, TSF), the view, the
## wing, the BETA near (by class and range, the nearest of each, the herds), the laser groups and
## ceiling, objectives, performance (fps, 1% low and worst frame over the last 30 s, hitches,
## draw calls, memory, the profiler's sections when on), the last minute's EVENTS (EventLog: the
## radio, kills, damage, deaths, mode / weapon / view changes, warnings, keys), errors and the
## engine log's last LOG_TXT lines.
##
## WHERE IT ALL GOES (the Developer 2026-12-12: "make sure the del key bug reports get saved into the same folder as the game
## files, under a bugreports folder"): a bugreports/ folder (debug_file())
##   exported build   next to the game's .exe; not writable: Documents/NeverDieInVain/
##   dev / editor     in the project's folder (git and Godot's import leave it alone)
## with one player-debug_<date>_<time>.txt per launch and a folder and zip per report.
##   tests            Crash.test_path (per process; never the real one)
## Over MAX_TXT_MB it's moved to player-debug.old.txt at the next launch's first report.
##
##   bugreports/<YYYYMMDD_HHMMSS>/
##       note.txt        the same text as the entry in player-debug.txt (+ the session header);
##                       the flagged voice line, if ticked
##       screenshot.png  the frame from the moment Delete was pressed (headless: skipped)
##       state.json      the game state at the press (player, wing, BETA, story, laser ceiling,
##                       radio, settings, FPS; in the lounge: room, people, terminals)
##       log_tail.txt    the last LOG_LINES lines of this session's log (Crash)
##   bugreports/<YYYYMMDD_HHMMSS>.zip   the same files: one file to send
##
## Sending (scripts/bug_send.gd): SAVE never sends anything itself. In the players' build the saved reports are put by, and
## closing the game asks whether to send them to the Developer, all in one upload (scripts/bug_quit.gd).
##
## Pausing: a solo sortie stops (get_tree().paused, the window runs ALWAYS) and resumes exactly as
## it was (an open Esc menu / P pause stays paused). Multiplayer can't stop the shared world: only
## this machine's controls are held (as while typing in the chat) and the snapshot says so. The
## lounge and menus never pause (as the Esc menu); the lounge pilot stands still meanwhile.
## The window is an exclusive embedded Window: every key goes to it, none leaks into the game.
##
## Voice lines: the old DEV FLAG key (scripts/dev_flags.gd) is folded in. The window lists the
## line(s) on the air at the press (or ended in the last 3 s) with a FLAG THIS VOICE LINE box and
## a reason; ticked, SAVE also appends the usual record to dev_flags.jsonl (tools/dev_flags_report.py).
##
## Privacy: nothing secret leaves the PC. Settings keys that look secret (key / token / password /
## secret) are never put in state.json; every file is run through redact(): the secrets Crash
## knows, the settings file's secret values, the API-key environment variables, key-like strings
## (sk-or-..., long hex / base64, UUIDs), IP addresses and the user's home folder (-> <HOME>).
## Other players appear by slot and callsign only. The window says so (PRIVACY, also in the build README) and has
## an INCLUDE SCREENSHOT box (on each note; untick: no screenshot.png, the entry says "left out by the player").
##
## Cost: nothing per frame (no _process); _input checks one key. Built on first use. (EventLog's
## ring is the only always-on part: scripts/event_log.gd.)
## Tests write user://bug_snapshots_test (Crash.testing / Game.automated), never the real folder; --bugnote-home=<dir>:
## as a build whose .exe is in <dir>.
## TEST: --bugnote-test=sortie|lounge|mp, --bugnote-at=<mission t>[,...] (scripts/bug_note_test.gd).

const AMBER := Color(1.0, 0.68, 0.2)
const CYAN := Color(0.45, 0.85, 1.0)
const DIM := Color(0.62, 0.8, 0.9)
const LOG_LINES := 400
const KEEP := 40  # snapshots kept (older folders and zips pruned)
const REASONS := ["", "VOICE", "LINE", "TIMING", "MIX"]
const SECRET_KEY := "(?i)(key|token|password|passwd|secret|auth)"
const KEY_ENVS := ["OPENROUTER_API_KEY", "ELEVENLABS_API_KEY", "ELEVEN_API_KEY", "DUCKDNS_TOKEN", "OPENAI_API_KEY", "ANTHROPIC_API_KEY"]

const DEBUG_FILE := "player-debug.txt"  # (tests; a real run writes DEBUG_DIR/player-debug_<session>.txt: _session_file)
const DEBUG_DIR := "bugreports"
const LOG_TXT := 150  # engine log lines in each player-debug.txt entry
const EVENT_S := 60.0  # the entry's EVENTS: this many seconds back (and at least EVENT_MIN of the newest)
const EVENT_MIN := 15
const MAX_TXT_MB := 8.0
## Shown in the window (and in the build's README): what a report holds, and that nothing is sent.
const PRIVACY := "Saved on this PC only: nothing is sent anywhere. A report holds your note, the screenshot (if ticked), the game's state, the last part of the game's log and your PC's specs (Windows version, CPU, GPU, RAM, graphics settings). No personal information is collected or sent. It's a plain text file: open it and read it before you send it."
const KIND_NAMES :={"tank": "Tank-class", "warrior": "Warrior-class", "grappler": "Grappler-class", "destroyer": "Destroyer-class", "laser": "Laser-class"}

## (The reports are put by to be sent: BugSend.collects)
const PRIVACY_SEND := "SAVE keeps the report on this PC. When you close the game, it asks if you want to send your reports to the Developer, through Sentry (a bug report service). A report holds your note, the screenshot (if ticked), the game's state, the last part of the game's log and your PC's specs (Windows version, CPU, GPU, RAM, graphics settings). No personal information is collected or sent."

static var inst: BugNote
static var is_open := false
static var dir := ""  # the reports' folders and zips: beside player-debug_<...>.txt, found at the first SAVE (debug_file())
static var debug_path := ""  # player-debug.txt, absolute (debug_file())
static var _session_done := false  # this launch's SESSION header is in the file
static var _next_n := 0  # the next REPORT #

var last_folder := ""  # the last saved snapshot (user:// path)
var last_zip := ""
var last_report_n := 0  # the last REPORT # appended to player-debug.txt
var last_entry := ""  # (tests) its text
var paused_by_me := false  # (tests) this note paused the tree
var held_input := false  # (tests) this note held the player's controls

var _built := false
var _dim: ColorRect
var _win: Window
var _title: Label
var _ctx: Label
var _text: TextEdit
var _flag_box: VBoxContainer
var _flag_lines: Label
var flag_check: CheckBox
var shot_check: CheckBox  # (testers may leave the picture out; on by default every note)
var _reason: OptionButton
var _edit_page: VBoxContainer
var _saved_page: VBoxContainer
var _saved_label: Label
var _done_btn: Button
var _priv: Label

var _img: Image
var _shot_note := ""
var _state := {}
var _flag_entry := {}
var _pressed_at := ""
var _pressed_unix := 0.0
var _was_paused := false
var _was_mouse := Input.MOUSE_MODE_VISIBLE
var _player_ref: WeakRef
var _typed := false  # (this note holds the pilot's controls on PilotMech.type_hold's count)
var _lounge_ref: WeakRef
var _re_cache := {}
var _body := ""  # the entry's sections, written at the press (the note goes on top at SAVE)


## Called once by Game._ready (always: the window works in every build).
static func setup(parent: Node) -> void:
	if Crash.testing or Game.automated():
		dir = "user://bug_snapshots_test"  # (tests never write the Developer's folder)
	inst = BugNote.new()
	parent.add_child(inst)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--bugnote-test="):
			var t: Node = load("res://scripts/bug_note_test.gd").new()
			t.set("mode", a.substr(15))
			parent.add_child(t)
		elif a.begins_with("--bugnote-at="):  # (Delete at these mission times: bug_note_test.gd "at")
			var t: Node = load("res://scripts/bug_note_test.gd").new()
			t.set("mode", "at")
			t.set("at_times", Array(a.substr(13).split(",", false)))
			parent.add_child(t)


func _ready() -> void:
	layer = 126
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	BugSend.setup(self)
	BugQuit.setup(self)


# ---- the key ----

func _input(e: InputEvent) -> void:
	if is_open or BugQuit.is_open or not (e is InputEventKey):
		return
	var k := e as InputEventKey
	if not k.pressed or k.echo or (k.physical_keycode != KEY_DELETE and k.keycode != KEY_DELETE):
		return
	if k.shift_pressed and DevFlags.on and DevFlags.quick:
		return  # (Shift+Delete: the DEV FLAG quick key, dev runs)
	var f := get_viewport().gui_get_focus_owner()
	if f is LineEdit or f is TextEdit:
		return  # (typing: Delete deletes)
	get_viewport().set_input_as_handled()
	open()


## Delete: grab the frame and the state now, then the window.
func open() -> void:
	if is_open:
		return
	_build()
	_pressed_at = Time.get_datetime_string_from_system(false, true)
	_pressed_unix = Time.get_unix_time_from_system()
	_img = null
	_shot_note = ""
	if DisplayServer.get_name() == "headless":
		_shot_note = "skipped (headless: nothing is drawn)"
	else:
		_img = get_viewport().get_texture().get_image()  # (the last frame: the window isn't drawn yet)
		if _img == null:
			_shot_note = "not captured (no frame)"
	_state = {}
	_flag_entry = {}
	if DevFlags.on and DevFlags.node != null:
		_flag_entry = DevFlags.node.capture("")
	is_open = true
	hold_game()
	_state = _snapshot()  # (after the pause flags: it records them)
	_body = _entry_body()  # (the text: from the live game, at the press)
	_fill()
	_dim.visible = true
	_edit_page.visible = true
	_saved_page.visible = false
	_win.reset_size()
	_win.popup_centered()
	_win.grab_focus()
	_text.grab_focus.call_deferred()
	LogBatch.out("BUGNOTE open (%s, %s)" % [_where(), "paused" if get_tree().paused else "live"])


## A window's up (this one, BugQuit's): pause (a solo sortie) or hold the controls (multiplayer, the lounge), the mouse free.
func hold_game() -> void:
	var tree := get_tree()
	var cs := tree.current_scene
	_was_paused = tree.paused
	paused_by_me = false
	held_input = false
	_player_ref = null
	_lounge_ref = null
	if _in_mission() and not Net.online():
		tree.paused = true
		paused_by_me = not _was_paused
	var p = cs.get("player") if cs != null and _in_mission() else null
	if p is PilotMech and is_instance_valid(p):
		_player_ref = weakref(p)
		if not _typed:  # (on type_hold's own count, as the PAUSE menu and Comms: a start-up that turns the controls on under the note
			# stands when it closes. It saved input_enabled and put that back, so the note opened online during a start-up left the
			# machine dead at 0 km/h: NDIV-3B's PAUSE menu bug, here too)
			_typed = true
			p.type_hold += 1
		held_input = true
	if cs != null and (cs.scene_file_path.ends_with("lounge.tscn") or cs.scene_file_path.ends_with("chibi_lobby.tscn")):
		_lounge_ref = weakref(cs)
		held_input = true
	_was_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _in_mission() -> bool:
	var cs := get_tree().current_scene
	return cs != null and cs.scene_file_path.ends_with("main.tscn")


func _where() -> String:
	var cs := get_tree().current_scene
	if cs == null:
		return "?"
	return cs.scene_file_path.get_file().get_basename()


## Close the window (saved or not): everything back the way it was.
func close() -> void:
	if not is_open:
		return
	is_open = false
	_win.hide()
	_dim.visible = false
	_img = null
	release_game()
	LogBatch.out("BUGNOTE closed")


## hold_game() undone.
func release_game() -> void:
	if paused_by_me:
		get_tree().paused = _was_paused
	paused_by_me = false
	var p = _player_ref.get_ref() if _player_ref != null else null
	if p != null and _typed:
		p.type_hold = maxi(p.type_hold - 1, 0)
	_typed = false
	_player_ref = null
	_lounge_ref = null
	held_input = false
	Input.mouse_mode = _was_mouse


## The lounge asks: hold the pilot still while the note is up.
static func holding() -> bool:
	return is_open or BugQuit.is_open


# ---- the window ----

func _build() -> void:
	if _built:
		return
	_built = true
	_dim = ColorRect.new()
	_dim.color = Color(0.0, 0.01, 0.02, 0.45)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim.visible = false
	add_child(_dim)
	_win = Window.new()
	_win.borderless = true
	_win.unresizable = true
	_win.transient = true
	_win.exclusive = true
	_win.wrap_controls = true
	_win.visible = false
	_win.title = "BUG NOTE"
	_win.close_requested.connect(close)
	add_child(_win)
	var keys := _Keys.new()
	keys.note = self
	_win.add_child(keys)
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.01, 0.03, 0.05, 0.96)
	sb.border_color = AMBER
	sb.set_border_width_all(1)
	sb.border_width_left = 3
	sb.set_content_margin_all(16)
	panel.add_theme_stylebox_override("panel", sb)
	panel.custom_minimum_size = Vector2(620, 0)
	_win.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	panel.add_child(col)
	_title = _label("// BUG NOTE", 17, AMBER)
	col.add_child(_title)
	_ctx = _label("", 13, DIM)
	_ctx.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ctx.custom_minimum_size = Vector2(588, 0)
	col.add_child(_ctx)
	_edit_page = VBoxContainer.new()
	_edit_page.add_theme_constant_override("separation", 8)
	col.add_child(_edit_page)
	_edit_page.add_child(_label("What happened? (what you saw, what you expected; Enter: new line)", 14, CYAN))
	_text = TextEdit.new()
	_text.custom_minimum_size = Vector2(588, 150)
	_text.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_text.add_theme_font_override("font", Game.font)
	_text.add_theme_font_size_override("font_size", 15)
	_text.gui_input.connect(_on_text_key)
	_edit_page.add_child(_text)
	_flag_box = VBoxContainer.new()
	_edit_page.add_child(_flag_box)
	_flag_lines = _label("", 13, DIM)
	_flag_lines.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_flag_lines.custom_minimum_size = Vector2(588, 0)
	_flag_box.add_child(_flag_lines)
	var fr := HBoxContainer.new()
	_flag_box.add_child(fr)
	flag_check = CheckBox.new()
	flag_check.text = "FLAG THIS VOICE LINE"
	flag_check.add_theme_font_override("font", Game.font)
	flag_check.add_theme_font_size_override("font_size", 14)
	flag_check.focus_mode = Control.FOCUS_NONE
	fr.add_child(flag_check)
	_reason = OptionButton.new()
	for r in REASONS:
		_reason.add_item("(no reason)" if r == "" else r)
	_reason.focus_mode = Control.FOCUS_NONE
	_reason.add_theme_font_size_override("font_size", 13)
	_reason.item_selected.connect(func(_i): flag_check.button_pressed = true)
	fr.add_child(_reason)
	shot_check = CheckBox.new()
	shot_check.text = "INCLUDE SCREENSHOT"
	shot_check.button_pressed = true
	shot_check.add_theme_font_override("font", Game.font)
	shot_check.add_theme_font_size_override("font_size", 14)
	shot_check.focus_mode = Control.FOCUS_NONE
	_edit_page.add_child(shot_check)
	_priv = _label(PRIVACY, 12, Color(DIM, 0.85))
	_priv.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_priv.custom_minimum_size = Vector2(588, 0)
	_edit_page.add_child(_priv)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_edit_page.add_child(row)
	row.add_child(_button("SAVE", save))
	row.add_child(_button("CANCEL", close))
	var hint := _label("Ctrl+Enter  save to %s      Esc  cancel" % DEBUG_FILE, 12, Color(DIM, 0.7))
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(hint)
	_saved_page = VBoxContainer.new()
	_saved_page.add_theme_constant_override("separation", 8)
	_saved_page.visible = false
	col.add_child(_saved_page)
	_saved_label = _label("", 14, Color(1.0, 0.93, 0.8))
	_saved_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_saved_label.custom_minimum_size = Vector2(588, 0)
	_saved_page.add_child(_saved_label)
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 10)
	_saved_page.add_child(row2)
	row2.add_child(_button("OPEN FOLDER", open_folder))
	_done_btn = _button("DONE", close)
	row2.add_child(_done_btn)
	row2.add_child(_label("Enter / Esc  back to the game", 12, Color(DIM, 0.7)))


## Window keys before anything else sees them (an inner node of the Window gets its _input first).
class _Keys extends Node:
	var note: BugNote

	func _input(e: InputEvent) -> void:
		if note == null or not BugNote.is_open or not (e is InputEventKey) or not e.pressed:
			return
		if e.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			note.close()
		elif note._saved_page.visible and (e.keycode == KEY_ENTER or e.keycode == KEY_KP_ENTER):
			get_viewport().set_input_as_handled()
			note.close()


## Ctrl+Enter in the text box: save (TextEdit would insert a line otherwise).
func _on_text_key(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and (e.keycode == KEY_ENTER or e.keycode == KEY_KP_ENTER) and (e.ctrl_pressed or e.meta_pressed):
		_text.accept_event()
		save()


func _fill() -> void:
	var online := Net.online()
	_title.text = "// BUG NOTE  -  " + ("PAUSED" if get_tree().paused else ("LIVE (MULTIPLAYER: the game carries on)" if online else "LIVE"))
	var m: Dictionary = _state.get("mission", {})
	var bits: Array = ["%s  %s" % [Version.full(), _pressed_at.replace("T", " ")]]
	if not m.is_empty():
		bits.append("%s  t %s" % [m.get("id", "?"), _clock(float(m.get("mission_t", 0.0)))])
		if _state.get("story", {}).has("beat"):
			bits.append("beat " + String(_state["story"]["beat"]))
	elif _state.has("lounge"):
		bits.append("lounge: " + String(_state["lounge"].get("area", "?")))
	bits.append("screenshot taken" if _img != null else "no screenshot (%s)" % _shot_note)
	_ctx.text = "   ".join(bits)
	_text.text = ""
	flag_check.button_pressed = false
	shot_check.button_pressed = true
	shot_check.visible = _img != null
	_priv.text = PRIVACY_SEND if BugSend.collects() else PRIVACY
	_reason.select(0)
	_flag_box.visible = DevFlags.on and not _flag_entry.is_empty()
	if _flag_box.visible:
		var ls: Array = _flag_entry.get("lines", [])
		if ls.is_empty():
			_flag_lines.text = "Voice: nothing on the air (a flag records the moment)."
		else:
			var t := "Voice on the air: "
			var parts: Array = []
			for l in ls.slice(0, 3):
				var sub := String(l.get("subtitle", "")) if String(l.get("subtitle", "")) != "" else String(l.get("en", ""))
				sub = sub.get_slice("\n", sub.get_slice_count("\n") - 1)
				parts.append("%s - %s (%s)" % [l.get("speaker_name", "?"), sub.left(70), l.get("id", "")])
			_flag_lines.text = t + "\n".join(parts)


func _clock(s: float) -> String:
	return "%d:%02d" % [int(s) / 60, int(s) % 60]


# ---- save ----

## SAVE: the folder, the zip, the entry in player-debug.txt, the dev flag (ticked), the toast.
## Returns the folder ("" failed). In the players' build it's put by to be sent when the game closes (BugSend.hold).
func save() -> String:
	if not is_open or _saved_page.visible:
		return ""
	var stamp := _stamp()
	if _real():
		dir = debug_file().get_base_dir()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var out := dir.path_join(stamp)
	var n := 1
	# (make_dir fails on a folder that's there: two copies of the game saving the same second never share one)
	while DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(out)) or DirAccess.make_dir_absolute(ProjectSettings.globalize_path(out)) != OK:
		n += 1
		out = dir.path_join("%s_%d" % [stamp, n])
		if n > 50:
			push_warning("BUGNOTE can't make a folder in %s" % dir)
			return ""
	var secrets := _secret_values()
	var files := {}
	var shot := ""
	var img := _img
	if img != null and not shot_check.button_pressed:
		img = null
		_shot_note = "left out by the player"
	if img != null:
		shot = "screenshot.png"  # (written on a worker below, with the zip: see _pack)
	var flagged := false
	if flag_check.button_pressed and _flag_box.visible and DevFlags.node != null:
		var e := _flag_entry.duplicate(true)
		e["reason"] = REASONS[_reason.selected]
		e["bug_note"] = out.get_file()
		e["note"] = redact(_text.text, secrets)
		DevFlags.node.write(e)
		DevFlags.node._show(e, true)
		flagged = true
	# player-debug.txt: the session header once per launch, then this report's entry.
	var path := debug_file()
	if not _session_done:
		_start_session(path)
	var rn := _next_n
	var entry := redact(_entry_text(rn, out, shot, flagged), secrets)
	var head := "" if _session_done else redact(_session_header(), secrets)
	var ok := _append(path, head + entry)
	if not ok and _real():
		# (the folder stopped being writable: Documents instead, with a fresh header)
		debug_path = _docs_path()
		_start_session(debug_path)
		rn = _next_n
		entry = redact(_entry_text(rn, out, shot, flagged), secrets)
		head = redact(_session_header(), secrets)
		ok = _append(debug_path, head + entry)
		path = debug_path
	if ok:
		_session_done = true
		_next_n = rn + 1
		last_report_n = rn
		EventLog.add(EventLog.NOTE, "bug report #%d saved" % rn)
	last_entry = entry
	files["note.txt"] = redact(_session_header(), secrets) + entry
	files["state.json"] = redact(JSON.stringify(_state, "\t"), secrets)
	files["log_tail.txt"] = redact(Crash.log_tail(LOG_LINES), secrets)
	for fn in files:
		var f := FileAccess.open(out.path_join(fn), FileAccess.WRITE)
		if f:
			f.store_string(files[fn])
			f.close()
	last_folder = out
	var asks := BugSend.collects()
	if asks:
		BugSend.inst.hold(out, redact(_text.text, secrets), _state)
	# The 2560x1440 PNG's encode and the zip's deflate took ~1.5 s on the main thread (the Developer's
	# 0.6.7 report: the two worst "hitches" of the session were the bug notes themselves). A worker
	# does both now; tests and headless (no screenshot) keep it inline, so the files are there at once.
	if img != null and (not (Crash.testing or Game.automated()) or "--bugnote-async" in OS.get_cmdline_user_args()):  # (--bugnote-async: a test timing it)
		last_zip = out + ".zip"
		if _pack_task >= 0:
			WorkerThreadPool.wait_for_task_completion(_pack_task)
		_pack_task = WorkerThreadPool.add_task(_pack.bind(img, out), false, "bug note png + zip")
	else:
		_pack(img, out)
		last_zip = out + ".zip" if FileAccess.file_exists(out + ".zip") else ""
	_prune()
	var g := ProjectSettings.globalize_path(out)
	LogBatch.out("BUGNOTE saved report #%d to %s  (folder %s, zip %s)%s" % [rn, _home(path), _home(g), _home(ProjectSettings.globalize_path(last_zip)) if last_zip != "" else "FAILED",
		"  + voice flag" if flagged else ""])
	if ok:
		Crash._show_toast("Saved to %s (report #%d)" % [path, rn])
		_saved_label.text = "Saved to %s (report #%d)\n\nAfter the test, send the Developer that one file: every report you save goes into it.\nThis report's screenshot: %s" % [
			path, rn, g.path_join(shot) if shot != "" else "(none: %s)" % _shot_note]
	else:
		Crash._show_toast("BUG NOTE: couldn't write %s; saved %s" % [path, g])
		_saved_label.text = "Couldn't write %s.\nThe report is in this folder instead (one .zip to send):\n%s" % [path, g]
	if asks:
		_saved_label.text = "Saved on this PC (report #%d):\n%s\n\nWhen you close the game, it'll ask if you want to send your reports to the Developer." % [rn, g]
	_edit_page.visible = false
	_saved_page.visible = true
	_win.reset_size()
	_win.move_to_center()
	_done_btn.grab_focus.call_deferred()
	return out


## OPEN FOLDER: the file manager, player-debug.txt selected (tests: never).
func open_folder() -> void:
	if Crash.testing or Game.automated():
		LogBatch.out("BUGNOTE open folder (test: not opened) %s" % _home(debug_file()))
		return
	var p := debug_file()
	if FileAccess.file_exists(p):
		OS.shell_show_in_file_manager(p, true)
	else:
		OS.shell_open(p.get_base_dir())


# ---- player-debug.txt ----

## A player's (or the Developer's) own run, not a test: the reports go in the game's folder.
static func _real() -> bool:
	return not (Crash.testing or Game.automated()) or _base(true) != ""


## The game's folder: where the .exe is, or the project (dev). `flag`: only --bugnote-home's.
static func _base(flag := false) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--bugnote-home="):
			return a.substr(15)
	if flag:
		return ""
	return OS.get_executable_path().get_base_dir() if OS.has_feature("template") else ProjectSettings.globalize_path("res://")


## Where player-debug.txt goes: bugreports/ in the game's folder (Documents/NeverDieInVain/bugreports if that isn't
## writable), a per-process test file (tests).
static func debug_file() -> String:
	if debug_path != "":
		return debug_path
	if not _real():
		debug_path = ProjectSettings.globalize_path(Crash.test_path(DEBUG_FILE))
	else:
		var p := _session_file(_base())
		debug_path = p if _writable(p) else _docs_path()
	return debug_path


## One file per launch (the Developer 2026-10-17: a new text file each time the game is opened,
## not everything in one): <base>/bugreports/player-debug_<session>.txt, the session's stamp
## (the game's start date and time), so the files sort by when the game was started.
static func _session_file(base: String) -> String:
	var d := base.path_join(DEBUG_DIR)
	DirAccess.make_dir_recursive_absolute(d)
	if not OS.has_feature("template") and not FileAccess.file_exists(d.path_join(".gdignore")):
		var g := FileAccess.open(d.path_join(".gdignore"), FileAccess.WRITE)  # (in the project's folder: Godot would import the screenshots)
		if g != null:
			g.close()
	# The game's start time, readable: player-debug_2026-10-17_12-35-42.txt (from the session id's
	# stamp, YYYYMMDD_HHMMSS_pid; another copy started the same second gets its pid added).
	var sid := Crash.session_id
	var t := Time.get_datetime_dict_from_system()
	var stamp := "%04d-%02d-%02d_%02d-%02d-%02d" % [t.year, t.month, t.day, t.hour, t.minute, t.second]
	if sid.length() >= 15 and sid[8] == "_":
		stamp = "%s-%s-%s_%s-%s-%s" % [sid.substr(0, 4), sid.substr(4, 2), sid.substr(6, 2), sid.substr(9, 2), sid.substr(11, 2), sid.substr(13, 2)]
	var p := d.path_join("%s_%s.txt" % [DEBUG_FILE.get_basename(), stamp])
	if FileAccess.file_exists(p) and sid.length() > 16:
		p = d.path_join("%s_%s_%s.txt" % [DEBUG_FILE.get_basename(), stamp, sid.substr(16)])
	return p


static func _docs_path() -> String:
	var d := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	if d == "":
		d = OS.get_user_data_dir()
	return _session_file(d.path_join("NeverDieInVain"))


static func _writable(p: String) -> bool:
	if FileAccess.file_exists(p):
		var f := FileAccess.open(p, FileAccess.READ_WRITE)
		return f != null
	var f := FileAccess.open(p, FileAccess.WRITE)
	if f == null:
		return false
	f.close()
	DirAccess.remove_absolute(p)  # (the probe: the real file comes with the first report)
	return true


## First report this launch: an oversized file is moved aside; the numbering carries on.
func _start_session(path: String) -> void:
	_next_n = 1
	if not FileAccess.file_exists(path):
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var size := f.get_length()
	f.close()
	if size > MAX_TXT_MB * 1048576.0:
		var old := path.get_basename() + ".old.txt"
		DirAccess.remove_absolute(old)
		DirAccess.rename_absolute(path, old)
		return
	var last := 0
	for m in _rx("(?m)^REPORT #(\\d+)").search_all(FileAccess.get_file_as_string(path)):
		last = maxi(last, int(m.get_string(1)))
	_next_n = last + 1


func _append(path: String, text: String) -> bool:
	var f: FileAccess
	if FileAccess.file_exists(path):
		f = FileAccess.open(path, FileAccess.READ_WRITE)
		if f:
			f.seek_end()
	else:
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		f = FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_warning("BUGNOTE can't write %s (%s)" % [_home(path), error_string(FileAccess.get_open_error())])
		return false
	f.store_string(text)
	f.close()
	return true


const RULE := "################################################################################\n"
const LINE := "================================================================================\n"


## Once per launch: the machine and the settings.
func _session_header() -> String:
	var L := PackedStringArray()
	L.append("\n" + RULE)
	L.append("#  NEVER DIE IN VAIN  -  PLAYER DEBUG  -  SESSION %s\n" % Crash.session_id)
	L.append(RULE)
	L.append("(One file for the Developer: each Delete report this session is appended below, numbered.)\n\n")
	L.append(machine_info())
	L.append("Pilot       callsign %s   rank %s   sorties %s\n" % [Pilots.me.get("callsign", "-"), Pilots.me.get("rank", "-"), Pilots.me.get("sorties", "-")])
	L.append("Snapshots   %s  (each report's screenshot.png and a .zip)\n" % ProjectSettings.globalize_path(dir))
	return "".join(L)


## The machine and the settings (the session header's; the FPS benchmark's results file too, scripts/fps_bench.gd):
## version, build, OS, CPU, GPU + driver, screen, window, every graphics option, audio, input devices.
func machine_info() -> String:
	var L := PackedStringArray()
	var vi := Engine.get_version_info()
	L.append("Game        %s   (%s)\n" % [Version.full(), "exported build" if OS.has_feature("template") else "dev run from the project"])
	L.append("Commit      %s%s\n" % [Version.build(), ("   built " + Version._date) if Version._date != "" else ""])
	L.append("Godot       %s\n" % vi.get("string", "?"))
	L.append("Mods        %s\n" % Mods.summary())  # (scripts/mods.gd: the mods this launch loaded, with their versions)
	L.append("Started     %s\n" % String(Crash._lock.get("started", "?")).replace("T", " "))
	L.append("Report at   %s\n" % Time.get_datetime_string_from_system(false, true).replace("T", " "))
	L.append("OS          %s %s   locale %s\n" % [OS.get_name(), OS.get_version(), OS.get_locale()])
	var mem := OS.get_memory_info()
	L.append("CPU         %s   (%d threads)   RAM %.1f GB (free %.1f GB)\n" % [OS.get_processor_name(), OS.get_processor_count(),
		float(mem.get("physical", 0)) / 1073741824.0, float(mem.get("free", 0)) / 1073741824.0])
	var drv := OS.get_video_adapter_driver_info()
	L.append("GPU         %s / %s   (%s)\n" % [RenderingServer.get_video_adapter_vendor(), RenderingServer.get_video_adapter_name(), _adapter_type()])
	L.append("GPU driver  %s   API %s   renderer %s (%s)\n" % [" ".join(drv) if not drv.is_empty() else "?", RenderingServer.get_video_adapter_api_version(),
		RenderingServer.get_current_rendering_method(), RenderingServer.get_current_rendering_driver_name()])
	if DisplayServer.get_name() == "headless":
		L.append("Display     headless (no window)\n")
	else:
		var sc := DisplayServer.window_get_current_screen()
		var ss := DisplayServer.screen_get_size(sc)
		L.append("Screen      %dx%d @ %.0f Hz   scale %.2f   (%d screens)\n" % [ss.x, ss.y, DisplayServer.screen_get_refresh_rate(sc), DisplayServer.screen_get_scale(sc), DisplayServer.get_screen_count()])
		var ws := get_window().size
		L.append("Window      %dx%d   %s   vsync %s   fps cap %s\n" % [ws.x, ws.y, _win_mode(), _vsync_name(), str(Engine.max_fps) if Engine.max_fps > 0 else "none"])
	L.append("Graphics    preset %s   (TSF model %s)\n" % [Game.quality_label(), MechModel.style_default])
	for k in Game.GFX_ORDER:
		if Game.GFX.has(k):
			var label := String(Game.GFX[k].get("label", k))
			L.append("  %s %s\n" % [(label + " ").rpad(30, "."), Game.gfx_name(k)])
	L.append("Audio       driver %s   device '%s'   %d Hz   latency %.0f ms   master volume %d%%   subtitles %s\n" % [AudioServer.get_driver_name(),
		AudioServer.output_device, AudioServer.get_mix_rate(), AudioServer.get_output_latency() * 1000.0, roundi(Game.master_volume), Game.subs])
	var pads: Array = []
	for j in Input.get_connected_joypads():
		pads.append("#%d %s" % [j, Input.get_joy_name(j)])
	L.append("Input       keyboard + mouse%s   gamepads: %s\n" % ["   touchscreen" if DisplayServer.is_touchscreen_available() else "", ", ".join(pads) if not pads.is_empty() else "none"])
	return "".join(L)


func _adapter_type() -> String:
	match RenderingServer.get_video_adapter_type():
		RenderingDevice.DEVICE_TYPE_DISCRETE_GPU:
			return "discrete"
		RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU:
			return "integrated"
		RenderingDevice.DEVICE_TYPE_VIRTUAL_GPU:
			return "virtual"
		RenderingDevice.DEVICE_TYPE_CPU:
			return "CPU (software)"
	return "type unknown"


func _win_mode() -> String:
	match DisplayServer.window_get_mode():
		DisplayServer.WINDOW_MODE_FULLSCREEN:
			return "borderless fullscreen"
		DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
			return "exclusive fullscreen"
		DisplayServer.WINDOW_MODE_MAXIMIZED:
			return "maximized"
		DisplayServer.WINDOW_MODE_MINIMIZED:
			return "minimized"
	return "windowed"


func _vsync_name() -> String:
	match DisplayServer.window_get_vsync_mode():
		DisplayServer.VSYNC_DISABLED:
			return "off"
		DisplayServer.VSYNC_ADAPTIVE:
			return "adaptive"
		DisplayServer.VSYNC_MAILBOX:
			return "mailbox"
	return "on"


## The entry: its title, the typed note, the sections captured at the press.
func _entry_text(n: int, folder: String, shot: String, flagged: bool) -> String:
	var L := PackedStringArray()
	L.append("\n" + LINE)
	L.append("REPORT #%d   %s   (session %s)\n" % [n, _pressed_at.replace("T", " "), Crash.session_id])
	L.append(LINE)
	L.append("NOTE (typed by the player)\n")
	var note := _text.text.strip_edges()
	for ln in (note if note != "" else "(nothing typed)").split("\n"):
		L.append("  | " + ln + "\n")
	L.append("\nFILES\n")
	var g := ProjectSettings.globalize_path(folder)
	L.append("  Screenshot: %s\n" % (g.path_join(shot) if shot != "" else _shot_note))
	L.append("  Snapshot folder: %s  (+ .zip: state.json, log_tail.txt, note.txt)\n" % g)
	if flagged:
		var ls: Array = _flag_entry.get("lines", [])
		L.append("\nVOICE LINE FLAGGED (dev_flags.jsonl, reason %s)\n" % (REASONS[_reason.selected] if REASONS[_reason.selected] != "" else "none"))
		L.append("  Voice line flagged:\n")
		if ls.is_empty():
			L.append("  (nothing on the air)\n")
		for l in ls:
			L.append("  %s  %s (%s): %s\n     files: %s\n" % [l.get("id", ""), l.get("speaker_name", ""), l.get("voice", ""),
				String(l.get("subtitle", "")).replace("\n", " / ") if String(l.get("subtitle", "")) != "" else l.get("en", ""), ", ".join(l.get("files", []))])
	L.append(_body)
	return "".join(L)


## Everything but the note, from the live game at the press. Each section on its own: one that
## fails says "(unavailable)" and the rest still come.
func _entry_body() -> String:
	var t := ""
	var cs := get_tree().current_scene
	t += _sec("WHEN / WHERE", _t_where)
	t += _sec("MULTIPLAYER", _t_net)
	if _in_mission():
		t += _sec("PLAYER", func(): return _t_player(cs))
		t += _sec("VIEW", func(): return _t_view(cs))
		t += _sec("BUILDINGS (their draw tiers, the nearest groups)", _t_buildings)
		t += _sec("WING", func(): return _t_wing(cs))
		t += _sec("DEATHS (every machine lost this mission: cause + its last hits)", DeathLog.report)
		t += _sec("BETA", func(): return _t_beta(cs))
		t += _sec("LASER-CLASS / CEILING", func(): return _t_lasers(cs))
		t += _sec("OBJECTIVES", func(): return _t_objectives(cs))
	elif cs != null and cs.scene_file_path.ends_with("lounge.tscn"):
		t += _sec("LOUNGE", func(): return _t_lounge(cs))
	elif cs != null and cs.scene_file_path.ends_with("chibi_lobby.tscn"):
		t += _sec("ISO BASE", func(): return "  %s
" % _brief(_state.get("iso", {}), 600))
	t += _sec("PERFORMANCE", func(): return _t_perf(cs))
	t += _sec("EVENTS (the last %d s, oldest first; times before the report)" % int(EVENT_S), _t_events)
	t += _sec("ERRORS (captured this session)", _t_errors)
	t += _sec("ENGINE LOG (the last %d lines)" % LOG_TXT, func(): return Crash.log_tail(LOG_TXT).indent("  "))
	return t + "\n(end of report)\n"


func _sec(title: String, f: Callable) -> String:
	var v = f.call()  # (a script error in a section leaves it null: the rest still come)
	return "\n" + title + "\n" + (String(v) if v is String and v != "" else "  (unavailable)\n")


func _t_where() -> String:
	var t := ""
	var up := Time.get_unix_time_from_system() - float(Crash._lock.get("started_unix", Time.get_unix_time_from_system()))
	t += "  Real time: %s   (session %s in)\n" % [_pressed_at.replace("T", " "), _clock(up) if up < 3600 else "%dh %02dm" % [int(up) / 3600, int(up) % 3600 / 60]]
	t += "  Version: %s   Build: %s   Terrain: v%d\n" % [Version.full(), Version.build(), Terrain.loaded_version]
	t += "  Scene: %s\n" % _where()
	var m: Dictionary = _state.get("mission", {}) if _state.get("mission") is Dictionary else {}
	t += "  Mission: %s%s\n" % [m.get("id", "(none)") if _in_mission() else "(none)", "  (debug flight)" if Game.debug_flight else ""]
	if _in_mission():
		if m.has("seed") or m.has("tier"):
			t += "  Sortie: type %s   tier %s   grade %s   threat %s   zone %s   seed %s\n" % [m.get("type", "-"), m.get("tier", "-"), m.get("grade", "-"),
				m.get("threat", "-"), m.get("zone", "-"), m.get("seed", "-")]
		else:
			t += "  Sortie: (a fixed mission: no sortie roll)\n"
		t += "  Zone: %s\n" % (Terrain.zone if Terrain.zone != "" else "(the corridor)")
		if m.has("picks"):
			t += "  Picks: %s\n" % m["picks"]
		t += "  Mission time: %s (%.1f s)   kills %s   weapons %s (the wing)\n" % [_clock(float(m.get("mission_t", 0.0))), float(m.get("mission_t", 0.0)), m.get("kills", "-"),
			"HOLD" if WeaponsOrder.hold else "FREE"]
		var st: Dictionary = _state.get("story", {}) if _state.get("story") is Dictionary else {}
		t += "  Beat: %s  (%.1f s in)%s\n" % [st.get("beat", "-"), float(st.get("beat_t", 0.0)), ("  detour " + str(st["detour"])) if st.get("detour") else ""]
		if Game.flight_callsign != "":
			t += "  Flight: %s\n" % Game.flight_callsign
	var net := Net.online()
	t += "  Multiplayer: %s\n" % ("%s, slot %d, %d pilots (the game was NOT paused: others were flying)" % [Net.role, Net.my_slot, Net.roster.size()] if net else "solo")
	t += "  Paused for the note: %s\n" % ("yes" if paused_by_me else ("already paused" if _was_paused else "no (only your controls were held)" if held_input else "no"))
	return t


func _t_net() -> String:
	if not Net.online():
		return "  solo (no network)\n"
	var t := "  Role: %s   my slot %d   ping to host %d ms   loss %.1f%%\n" % [Net.role, Net.my_slot, roundi(Net.rtt_s() * 1000.0), Net.loss_pct(1)]
	for sl in Net.roster:
		var r: Dictionary = Net.roster[sl]
		var peer := int(r.get("peer", 0))
		var link := ""
		if Net.role == "host" and peer > 1:
			link = "ping %d ms  loss %.1f%%" % [Net.ping_ms(peer), Net.loss_pct(peer)]
		elif peer == 1:
			link = "host"
		t += "  slot %s  %s  %s%s\n" % [sl, String(r.get("name", "?")), link, "  (you)" if int(sl) == Net.my_slot else ""]
	var w := Net.wire_totals()
	t += "  Traffic this session: sent %.0f KB, received %.0f KB\n" % [w.x / 1024.0, w.y / 1024.0]
	return t


func _t_player(m: Node) -> String:
	var p = m.get("player")
	if not (p is PilotMech) or not is_instance_valid(p):
		return "  (no player machine)\n"
	var t := ""
	var v: Vector3 = p.vel
	t += "  Slot %d   callsign %s\n" % [p.slot, Pilots.me.get("callsign", "-")]
	t += "  Position: x %.0f  y %.0f  z %.0f   altitude %.0f m   AGL %.1f m\n" % [p.pos.x, p.pos.y, p.pos.z, p.pos.y, p.agl]
	t += "  Speed: %.0f km/h (ground %.0f, vertical %+.1f m/s)   heading %03d (%s)   velocity toward %03d\n" % [v.length() * 3.6, Vector2(v.x, v.z).length() * 3.6, v.y,
		roundi(fposmod(-rad_to_deg(p.yaw), 360.0)), _compass(fposmod(-rad_to_deg(p.yaw), 360.0)), roundi(_hdg(v))]
	var mode := Hud.mode_text(p)
	var bits: Array = [mode, "phase " + String(p.phase)]
	for k in ["boosting", "walk_slow", "landing", "grounded", "downed", "pinned", "overheated", "jump_lost", "dismounted"]:
		if p.get(k):
			bits.append(k)
	if p.noe:
		bits.append("NOE assist %s, throttle %d%%" % ["on" if p.assist else "off", roundi(p.cruise * 100.0)])
	if p.hover:
		bits.append("terrain assist " + ("on" if p.hover_assist else "off"))
	if not (p.formation as Dictionary).is_empty():
		bits.append("formation lock")
	if float(p.stun_t) > 0.0:
		bits.append("stunned %.1f s" % p.stun_t)
	if not p.alive:
		bits.append("DEAD (%s)" % p.cause)
	t += "  Mode: %s\n" % ", ".join(bits)
	var hp: Array = []
	for k in p.parts:
		var mx := float(p.part_hp.get(k, 100.0))
		if not p.pintles_fitted and String(k).ends_with("_pintle"):
			continue
		hp.append("%s %d%%" % [k, roundi(100.0 * float(p.parts[k]) / mx)])
	t += "  Health: %s\n" % "  ".join(hp)
	t += "  Propellant: %.0f%%   heat %.0f%s   BETA clinging: %d\n" % [p.propellant, p.heat, " (OVERHEATED)" if p.overheated else "", p.latched]
	var w = m.get("weapons")
	if w != null and is_instance_valid(w):
		t += "  Weapons: loadout %s   pintles %s (load %s, fitted %s)   safeties arms %s / pintles %s   fire selector %s\n" % [w.loadout_name,
			"DEPLOYED" if w.use_pintles else "stowed", w.pintle_load, "yes" if p.pintles_fitted else "no", "SAFE" if w.safe.get("arms") else "ARMED",
			"SAFE" if w.safe.get("pintles") else "ARMED", w.mode_text()]
		if String(w.pintle_lock) != "" or String(w.arms_lock) != "":
			t += "    locks: pintles '%s'  arms '%s'\n" % [w.pintle_lock, w.arms_lock]
		for slot in ["arms", "pintles"]:
			var gs: Array = w.guns.get(slot, [])
			for i in gs.size():
				var g: Dictionary = gs[i]
				var line := "    %s[%d] %s: " % [slot, i, g.get("name", "?")]
				if g.get("melee", false):
					line += "melee / empty"
				elif g.has("mag"):
					line += "%d / %d in the magazine, %d spare magazines" % [int(g.get("left", 0)), int(g["mag"]), int(g.get("spare", 0))]
					if float(g.get("reload", 0.0)) > 0.0:
						line += ", RELOADING (%.1f s in)" % float(g["reload"])
				else:
					line += "%d rounds" % int(g.get("left", 0))
				t += line + "\n"
	var tsf = Pilots.me.get("tsf")
	t += "  TSF: model %s   livery %s\n" % [MechModel.style_default, _brief(tsf)]
	if tsf is Dictionary:
		t += "    hands: %s   pylons %s\n" % [Livery.hands_text(tsf), String(Livery.PINTLE_NAMES.get(Livery.normalize(tsf)["pintle"], ""))]
	var look = Pilots.me.get("look")
	t += "  Pilot look / outfit: %s\n" % _brief(look)
	return t


func _t_view(m: Node) -> String:
	var vb := (1 if m.get("chase") else 0) | (2 if m.get("_chase_front") else 0) | (4 if m.get("_outside") else 0)
	var hud = m.get("hud")
	var tac = hud.get("tac") if hud != null and is_instance_valid(hud) else null
	if tac != null and is_instance_valid(tac) and tac.get("held"):
		vb |= 8
	var t := "  Camera: %s\n" % EventLog.view_name(vb)
	var zv = m.get("zoom")
	if zv != null and is_instance_valid(zv):
		# (the optics: the pilot's own zoom, or a story's slaved feed in the corner: LJ round 3 report #1)
		var fz: Dictionary = zv.get("_forced")
		if not fz.is_empty():
			t += "  Optics: SLAVED by %s, x%.0f, %.1f s left (the corner inset; Z closes it)%s\n" % [String(fz.get("by", "-")), float(fz.get("mag", 0.0)),
				float(fz.get("until", 0.0)) - float(zv.get("_clock")), "" if zv.get("shown") else " - waiting under another inset"]
		elif int(zv.get("level")) >= 0:
			t += "  Optics: the pilot's own zoom x%.0f\n" % zv.magnification()
	if hud != null and is_instance_valid(hud):
		t += "  Controls card (F1): %s\n" % ("open" if hud.show_controls else "closed")
	var pm = m.get("pause_menu")
	if pm != null and is_instance_valid(pm):
		t += "  Esc menu: %s\n" % ("open" if pm.get("is_open") else "closed")
	return t


## The buildings' LOD tiers as drawn now (the Developer 2026-11-19, the CITY LAB: "citys disappeared", the buildings gone
## off their foundations and back after flying away and returning): per group nearest the camera, each tier's node, the
## engine's range and whether the camera's in it, the painterly dissolve and what it keeps, and how many instances are
## stowed (a building down); the floating origin as the game and the shaders have it.
func _t_buildings() -> String:
	var pr = Game.props
	var cam: Camera3D = null  # (the world's: the current camera that sees furthest, not the cockpit's own near one)
	for c in get_tree().root.find_children("*", "Camera3D", true, false):
		var cc := c as Camera3D
		if cc.current and cc.is_inside_tree() and (cam == null or cc.far > cam.far):
			cam = cc
	if pr == null or cam == null or (pr.get("_lod_groups") as Array).is_empty():
		return ""
	var eye: Vector3 = cam.global_position + Game.origin
	var oxz := Vector2(Game.origin.x, Game.origin.z).round()  # (what Game / Main set as the shaders' origin_xz: global_shader_parameter_get is editor-only and logged an ERROR in every export report)
	var t := "  Camera (world) %s, near %.2f far %.0f; origin %s, shaders' origin_xz %s; buildings down %d of %d
" % [eye.round(), cam.near, cam.far,
		Vector2(Game.origin.x, Game.origin.z).round(), oxz, (pr.broken as PackedByteArray).count(1), (pr.broken as PackedByteArray).size()]
	var groups: Array = (pr._lod_groups as Array).duplicate()
	groups.sort_custom(func(a: Array, b: Array) -> bool:
		return (pr._lod_center(a[a.size() - 1], false) as Vector3).distance_to(cam.global_position) < (pr._lod_center(b[b.size() - 1], false) as Vector3).distance_to(cam.global_position))
	for gi_ in mini(groups.size(), 4):
		var g: Array = groups[gi_]
		t += "  group %d (%d buildings):
" % [gi_, (g[g.size() - 1][2] as Array).size()]
		for e in g:
			var n := e[0] as MultiMeshInstance3D
			if n == null or not is_instance_valid(n):
				t += "    (a tier freed)
"
				continue
			var c: Vector3 = pr._lod_center(e, false)
			var d := c.distance_to(cam.global_position)
			var in_range := (n.visibility_range_end <= 0.0 or d <= n.visibility_range_end) and (n.visibility_range_begin <= 0.0 or d >= n.visibility_range_begin)
			var fade = n.get_instance_shader_parameter(&"pl_fade")
			var plc = n.get_instance_shader_parameter(&"pl_c")
			var hid := 0
			var mm := n.multimesh
			if mm != null:
				for i in mm.instance_count:
					hid += 1 if mm.get_instance_transform(i).origin.y < -9000.0 else 0
			t += "    tier %d: %s, in tree %s, range %.0f-%.0f, camera %.0f m from its centre -> %s; painterly fade %s centre %s; %d instances (%d visible), %d stowed
" % [int(e[1]),
				"VISIBLE" if n.is_visible_in_tree() else "HIDDEN", n.is_inside_tree(), n.visibility_range_begin, n.visibility_range_end, d, "drawn" if in_range else "out of range",
				fade, plc, mm.instance_count if mm else -1, mm.visible_instance_count if mm else -1, hid]
	return t


func _t_wing(m: Node) -> String:
	var p = m.get("player")
	var me: Vector3 = p.pos if p is PilotMech and is_instance_valid(p) else Vector3.ZERO
	var t := ""
	var humans := {}
	if Net.online():
		for sl in Net.roster:
			humans[int(sl)] = String(Net.roster[sl].get("name", ""))
	var n := 0
	for w in Game.wing:
		if w == null or not is_instance_valid(w):
			continue
		n += 1
		var sl := int(w.get("slot")) if w.get("slot") != null else -1
		var cs := String(w.get("callsign")) if w.get("callsign") != null else str(sl)
		var kind: String = w.get_script().get_global_name() if w.get_script() != null else w.get_class()
		var human := humans.has(sl) and kind != "Wingman"
		var g := PilotGen.flying(sl) if sl >= 0 else {}
		var s := 0
		if w.get("alive"):
			s |= 1
		if w.get("phase") == "pod":
			s |= 2
		elif w.get("phase") == "foot":
			s |= 4
		if w.get("downed"):
			s |= 8
		if w.get("pinned"):
			s |= 16
		if w.get("panic") is String and w.get("panic") != "":
			s |= 32
		t += "  %s  (slot %d, %s%s)  %s\n" % [cs, sl, "HUMAN " + humans.get(sl, "") if human else "AI", (", " + String(g.get("class", g.get("rank", "")))) if not g.is_empty() else "",
			EventLog.wing_state(s, String(w.get("panic")) if w.get("panic") is String else "")]
		if not w.get("alive"):
			t += "      cause: %s\n" % w.get("cause")
			continue
		var wp: Vector3 = w.get("pos") if w.get("pos") is Vector3 else Vector3.ZERO
		var wv: Vector3 = w.get("vel") if w.get("vel") is Vector3 else Vector3.ZERO
		t += "      %s from you   speed %.0f km/h   AGL %.0f m   propellant %.0f%%   clingers %s\n" % [_rel(me, wp), wv.length() * 3.6,
			float(w.get("agl")) if w.get("agl") != null else -1.0, float(w.get("propellant")) if w.get("propellant") != null else -1.0, w.get("latched")]
		var parts = w.get("parts")
		if parts is Dictionary:
			var worst: Array = []
			for k in parts:
				var mx := float(PilotMech.PART_MAX.get(k, 100.0))
				if float(parts[k]) < mx - 0.5:
					worst.append("%s %d%%" % [k, roundi(100.0 * float(parts[k]) / mx)])
			t += "      damage: %s\n" % (", ".join(worst) if not worst.is_empty() else "none")
		if w.get("ammo") is Dictionary:
			t += "      ammo: %s   spare mags %s\n" % [_brief(w.get("ammo")), w.get("spare_mags")]
		if kind == "Wingman":
			t += "      AI: %s\n" % _ai_state(w, me)
	if n == 0:
		t += "  (no wing)\n"
	if LeadOrders.mode != "":
		t += "  LEAD'S ORDER: %s\n" % LeadOrders.NAMES[LeadOrders.mode]
	t += WingWatch.bug_text()  # (THE WATCHDOG's counts this mission)
	return t


func _ai_state(w: Object, me: Vector3) -> String:
	var bits: Array = []
	if w.get("scripted"):
		bits.append("scripted (story)")
	if w.get("story_park"):
		bits.append("parked")
	if w.get("_fight"):
		var tg = w.get("_target")
		if tg is Dictionary and not tg.is_empty():
			var tp: Vector3 = Swarm.bpos_or(tg, Vector3.ZERO)
			bits.append("fighting %s at %.0f m" % [KIND_NAMES.get(String(Swarm.bkind_or(tg, "")), String(Swarm.bkind_or(tg, "?"))), (w.get("pos") as Vector3).distance_to(tp)])
		else:
			bits.append("fighting")
	elif w.get("idle"):
		bits.append("standing easy")
	elif w.get("_calm"):
		bits.append("calm (no BETA near)")
	elif not w.get("story_park"):
		bits.append("on the move (no target)")
	bits.append("NOE" if w.get("noe") else "jump / walk")
	if w.get("haf"):
		bits.append("HAF")
	if w.get("slow_jump"):
		bits.append("slow jump")
	if float(w.get("_stall")) > 0.0 if w.get("_stall") != null else false:
		bits.append("hesitating %.1f s" % float(w.get("_stall")))
	if w.get("hold_fire"):
		bits.append("hold fire" + (" (cease fire)" if w.get("cease_fire") else ""))
	if w.get("berserk"):
		bits.append("BERSERK")
	if w.get("iff_block"):
		bits.append("friendly in the line of fire")
	if float(w.get("story_alt")) >= 0.0 if w.get("story_alt") != null else false:
		bits.append("story height %.0f m" % float(w.get("story_alt")))
	if w.get("stress") != null:
		bits.append("stress %.2f" % float(w.get("stress")))
	return ", ".join(bits)


func _t_beta(m: Node) -> String:
	var sw = m.get("swarm")
	if sw == null or not is_instance_valid(sw):
		return "  (no swarm)\n"
	var p = m.get("player")
	var me: Vector3 = p.pos if p is PilotMech and is_instance_valid(p) else Vector3.ZERO
	var my_slot: int = int(p.slot) if p is PilotMech and is_instance_valid(p) else 0
	var rings := [500.0, 1000.0, 3000.0]
	var by := {}  # kind -> [in 0.5, in 1, in 3, total]
	var nearest := {}  # kind -> [dist, creature]
	var loose := 0
	for c in sw.creatures:
		if not Swarm.balive_or(c, false):
			continue
		var k := String(Swarm.bkind_or(c, "?"))
		if not by.has(k):
			by[k] = [0, 0, 0, 0]
		var d := me.distance_to(Swarm.bpos_or(c, Vector3.ZERO))
		var row: Array = by[k]
		for i in 3:
			if d <= rings[i]:
				row[i] += 1
		row[3] += 1
		if not nearest.has(k) or d < float(nearest[k][0]):
			nearest[k] = [d, c]
		if Swarm.bdet_or(c, false) and d < 1000.0:
			loose += 1
	var t := "  %-17s %8s %8s %8s %9s\n" % ["", "<0.5 km", "<1 km", "<3 km", "alive"]
	var tot := [0, 0, 0, 0]
	for k in by:
		var row: Array = by[k]
		t += "  %-17s %8d %8d %8d %9d\n" % [KIND_NAMES.get(k, k), row[0], row[1], row[2], row[3]]
		for i in 4:
			tot[i] += row[i]
	t += "  %-17s %8d %8d %8d %9d\n" % ["ALL", tot[0], tot[1], tot[2], tot[3]]
	t += "  Nearest of each class:\n"
	for k in nearest:
		var c: Dictionary = nearest[k][1]
		t += "    %-16s %s   hp %s%s%s\n" % [KIND_NAMES.get(k, k), _rel(me, Swarm.bpos_or(c, Vector3.ZERO)), str(snappedf(float(Swarm.bhp_or(c, 0.0)), 0.1)),
			"  (loose, hunting)" if Swarm.bdet_or(c, false) else "", "  (engaged)" if c.get("engaged", false) else ""]
	var on_me: int = (sw.latched as Dictionary).get(my_slot, []).size() if sw.latched is Dictionary else 0
	t += "  On you: %d clinging   %d loose (out of their herds) within 1 km   active (not dormant) %d\n" % [on_me, loose, sw.awake_count()]
	t += "  Broken off and fighting (the swarm's cap counts these): %d of cap %d%s   dormant (broken off, parked) %d\n" % [sw._active.size(), sw.max_active, "  FULL" if sw.mass_held else "", sw._dormant.size()]
	var lat: Array = []
	for sl in sw.latched:
		if (sw.latched[sl] as Array).size() > 0:
			lat.append("slot %s: %d" % [sl, (sw.latched[sl] as Array).size()])
	if not lat.is_empty():
		t += "  Clinging by pilot: %s\n" % ", ".join(lat)
	# The herds (formations), nearest first.
	var herds: Array = []
	var ln = m.get("lasers")
	for bi in sw.blobs.size():
		var b: Dictionary = sw.blobs[bi]
		if b.get("gone", false):
			continue
		var alive := 0
		for c in b.get("creatures", []):
			if c is Dictionary and Swarm.balive_or(c, false):
				alive += 1
		if alive == 0:
			continue
		herds.append([me.distance_to(b.get("pos", Vector3.ZERO)), bi, alive])
	herds.sort_custom(func(a, b): return a[0] < b[0])
	t += "  Herds: %d alive (nearest %d):\n" % [herds.size(), mini(herds.size(), 10)]
	for h in herds.slice(0, 10):
		var b: Dictionary = sw.blobs[h[1]]
		# (its travel as measured, Swarm._attend's "av": "vel" is only the spawn drift, 0 for every herd a driver moves
		# (march / surge / assault), so every herd read "moving 0 km/h toward 180": the Developer's LASERJAGD notes 2026-10-21)
		var bv: Vector3 = b.get("av", b.get("vel", Vector3.ZERO))
		var nl := 0
		for l in sw.lasers:
			if Swarm.balive_or(l, false) and int(Swarm.bblob_or(l, -1)) == h[1]:
				nl += 1
		var bits: Array = []
		if b.get("asleep", false):
			bits.append("dormant (holding)")  # (BETA don't sleep: the Developer 2026-10-20)
		if b.get("engaged", false):
			bits.append("ENGAGED")
		if b.get("still", false):
			bits.append("at a stand")
		if b.get("line", false):
			bits.append("line")
		if b.has("column"):
			bits.append("column")
		if int(b.get("nest", -1)) >= 0:
			bits.append("Laser-class group %d" % int(b["nest"]))
		if nl > 0:
			bits.append("%d Laser-class%s" % [nl, " (confirmed)" if ln != null and is_instance_valid(ln) and ln.blob_confirmed(h[1]) else " (unconfirmed)"])
		t += "    #%d  %d BETA  %s   moving %.0f km/h toward %03d   %s\n" % [h[1], h[2], _rel(me, b.get("pos", Vector3.ZERO)), Vector2(bv.x, bv.z).length() * 3.6, roundi(_hdg(bv)), ", ".join(bits)]
	var swt = sw.get("stall_watch")
	if swt != null:
		# (the stall watch, --stall-watch / the SWARM BEHAVIOUR SOAK: the BETA stuck right now, scripts/stall_watch.gd)
		var st: Array = swt.active_list()
		t += "  Stall watch: %d stuck now (%d flagged this run: %s)\n" % [st.size(), int(swt.flags.size()), JSON.stringify(swt.counts)]
		for f in st:
			t += "    STALL %s #%d %s %.1f s at %s | %s | goal %s | lod %s\n" % [f["cause"], f["id"], f["kind"], f["for_s"], str(f["pos"]), f["state"], f["goal"], f["lod"]]
	return t


func _t_lasers(m: Node) -> String:
	var l = m.get("lasers")
	if l == null or not is_instance_valid(l):
		return "  (none)\n"
	var t := "  Ceiling over you: %s   margin %s   burn ceiling %s   (label %.0f m, %s)\n" % [_ft(l.ceiling), _ft(l.margin), _ft(l.burn), float(l.ceil_label),
		["no ceiling", "the ops ceiling", "a confirmed group's sight"][clampi(int(l.ceil_src), 0, 2)]]
	t += "  Laser-class threat level %d (0 clear, 1 exposure, 2 warning, 3 acquisition)   in sight %s   laser charge on you %d%%\n" % [int(l.level), "YES" if l.in_sight else "no", roundi(float(l.charge) * 100.0)]
	var sw = m.get("swarm")
	var p = m.get("player")
	var me: Vector3 = p.pos if p is PilotMech and is_instance_valid(p) else Vector3.ZERO
	if sw != null and is_instance_valid(sw) and sw.has_method("destroyer_charge_on") and p is PilotMech and is_instance_valid(p):
		# (the HUD's DESTROYER CHARGE warning's own read, Hud._d_warn_tick: the line above is the Laser-class' alone, and the
		# 2026-11-27 report's "threat level 0, charge on you 0%" under three Destroyer-class said nothing about them)
		var dc: Dictionary = sw.destroyer_charge_on(p.pos, Hud.D_WARN_S)
		var hd = m.get("hud")
		var shown: bool = hd != null and is_instance_valid(hd) and not (hd.d_warn as Dictionary).is_empty()
		if dc.is_empty():
			t += "  Destroyer-class charging you: no   (the HUD's DESTROYER CHARGE warning: %s)\n" % ("ON, holding" if shown else "off")
		else:
			var b: Array = Hud.d_warn_bearing(p, dc["pos"])
			t += "  Destroyer-class charging you: YES   #%d %s from %s (%+d deg off the nose, %d o'clock), %.1f s out, %d m, %d km/h, %d on you   (the HUD's DESTROYER CHARGE warning: %s)\n" % [int(dc["id"]),
				"winding up" if dc["wind"] else "charging", b[2], roundi(float(b[0])), int(b[1]), float(dc["tti"]), roundi(float(dc["dist"])), roundi(float(dc["v"]) * 3.6), int(dc["n"]),
				"ON" if shown else ("off: %d m up, over their backs" % roundi(p.agl) if p.agl >= Hud.D_WARN_AGL else "off")]
	if sw != null and is_instance_valid(sw):
		var groups := {}  # blob -> [alive lasers, pos]
		for c in sw.lasers:
			if Swarm.balive_or(c, false):
				var bi := int(Swarm.bblob_or(c, -1))
				if not groups.has(bi):
					# (where it really is: a Laser-class still in its herd rides the herd (blob + offset); its own "pos"
					# is only kept up once it's broken off: the 2026-10-26 report listed them kilometres from their herds)
					var cp: Vector3 = Swarm.bpos_or(c, Vector3.ZERO)
					if not bool(Swarm.bdet_or(c, true)) and bi >= 0 and bi < sw.blobs.size():
						cp = (sw.blobs[bi]["pos"] as Vector3) + (Swarm.boff_or(c, Vector3.ZERO) as Vector3)
					groups[bi] = [0, cp]
				groups[bi][0] += 1
		var conf: Array = []
		var unconf := 0
		for bi in groups:
			if bi >= 0 and l.blob_confirmed(bi):
				conf.append([me.distance_to(groups[bi][1]), bi, groups[bi][0], groups[bi][1]])
			else:
				unconf += 1
		conf.sort_custom(func(a, b): return a[0] < b[0])
		t += "  Laser-class groups: %d confirmed, %d not confirmed (the player doesn't see those)\n" % [conf.size(), unconf]
		for c in conf.slice(0, 8):
			t += "    group #%d: %d Laser-class   %s\n" % [c[1], c[2], _rel(me, c[3])]
	t += "  Sites: %d   reprieves %s\n" % [(l.sites as Array).size(), l.get("reprieves")]
	return t


func _t_objectives(m: Node) -> String:
	var t := ""
	var hud = m.get("hud")
	if hud != null and is_instance_valid(hud):
		if hud.objective != "":
			t += "  HUD objective: %s\n" % hud.objective.replace("\n", " / ")
		for o in hud.op_all:
			t += "  Objective %d: %s (%s)\n" % [o["n"], o["words"], {1: "done", -1: "failed", 0: "active"}[int(o["state"])]]
		if hud.objective_note != "":
			t += "  Note: %s\n" % hud.objective_note.replace("\n", " / ")
		if hud.prompt_text != "":
			t += "  Prompt: %s\n" % hud.prompt_text.replace("\n", " / ")
		if hud.key_banner != "":
			t += "  Key banner: %s\n" % hud.key_banner.replace("\n", " / ")
		var p = m.get("player")
		if p is PilotMech and is_instance_valid(p) and hud.waypoint != Vector3.ZERO:
			t += "  Waypoint (%s%s): %s\n" % [hud.marker_kind, (" '" + hud.marker_label + "'") if hud.marker_label != "" else "", _rel(p.pos, hud.waypoint)]
		if not (hud.evac as Dictionary).is_empty():
			var e: Dictionary = hud.evac
			t += "  Evacuation %s: out %s / %s, road %s, waiting %s, dead %s%s\n" % [e.get("town", ""), e.get("saved", 0), e.get("total", 0), e.get("road", 0),
				e.get("waiting", 0), e.get("dead", 0), "  ABANDONED" if e.get("abandoned", false) else ""]
		if not (hud.results as Array).is_empty():
			t += "  Mission over: %s\n" % hud.debrief_title
	var st: Dictionary = _state.get("story", {}) if _state.get("story") is Dictionary else {}
	for k in ["beat_objective", "beat_waypoint", "beat_marker_label", "beat_until", "beat_next", "timer", "ending", "lead_mode"]:
		if st.has(k) and st[k] != null and str(st[k]) != "" and str(st[k]) != "0":
			t += "  Story %s: %s\n" % [k.trim_prefix("beat_"), str(st[k]).left(200)]
	if not Game.sortie_live.is_empty():
		t += "  Sortie live: %s\n" % _brief(Game.sortie_live, 400)
	return t if t != "" else "  (none shown)\n"


func _t_lounge(l: Node) -> String:
	var d: Dictionary = _state.get("lounge", {}) if _state.get("lounge") is Dictionary else {}
	var t := "  Room: %s   sitting %s   ready %s   leader %s\n" % [d.get("area", "?"), d.get("sitting", "-"), d.get("is_ready", "-"), d.get("leader", "-")]
	t += "  Terminal / panel open: %s\n" % (d.get("panel", "") if str(d.get("panel", "")) != "" else "none")
	var o: Dictionary = d.get("others", {}) if d.get("others") is Dictionary else {}
	if not o.is_empty():
		t += "  Others: %s\n" % _brief(o, 400)
	var near: Array = d.get("near", []) if d.get("near") is Array else []
	if not near.is_empty():
		t += "  Near you:\n"
		for e in near.slice(0, 10):
			t += "    %s %s (%s) %.0f px\n" % [e.get("who", ""), e.get("name", ""), e.get("kind", ""), float(e.get("dist", 0.0))]
	var terms: Dictionary = d.get("terminals", {}) if d.get("terminals") is Dictionary else {}
	if not terms.is_empty():
		var parts: Array = []
		for k in terms:
			parts.append("%s %.0f px" % [k, float(terms[k].get("dist", 0.0))])
		t += "  Terminals: %s\n" % ", ".join(parts)
	return t


func _t_perf(cs: Node) -> String:
	var t := "  Now: %d fps   process %.2f ms   physics %.2f ms\n" % [Engine.get_frames_per_second(), Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0]
	for secs in [10.0, 30.0]:
		var fs := EventLog.frame_stats(secs)
		if fs.is_empty():
			continue
		t += "  Last %.0f s (%d frames, %.1f s): avg %.1f fps   1%% low %.1f fps   median %.1f ms   99th %.1f ms   worst %.1f ms   frames over 33 ms: %d, over 50 ms: %d\n" % [
			secs, fs["frames"], fs["secs"], fs["fps"], fs["low1"], fs["median_ms"], fs["p99_ms"], fs["worst_ms"], fs["over33"], fs["over50"]]
	var hs := EventLog.hitches(12)
	if hs.is_empty():
		t += "  Hitches (frames over %d ms): none this session\n" % EventLog.HITCH_MS
	else:
		var now := Time.get_ticks_msec()
		var parts: Array = []
		for h in hs:
			var why := String(h[3]) if h.size() > 3 else ""
			parts.append("%.0f ms %.1f s ago%s%s" % [h[1], (now - int(h[0])) / 1000.0, (" (T+%s)" % _clock(float(h[2]))) if float(h[2]) >= 0.0 else _hitch_where(float(h[2])),
				(" [%s]" % why) if why != "" and float(h[2]) >= 0.0 else ""])
		t += "  Hitches (over %d ms, newest first): %s\n" % [EventLog.HITCH_MS, "; ".join(parts)]
	t += "  Draw calls %d   primitives %d   objects drawn %d\n" % [Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)]
	var vp = cs.get("world_vp") if cs != null and _in_mission() else null
	if vp is SubViewport and is_instance_valid(vp):
		var gms := RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid())
		t += "  World view %dx%d   GPU %s\n" % [vp.size.x, vp.size.y, ("%.2f ms" % gms) if gms > 0.0 else "not measured (FPS COUNTER: DETAILED measures it)"]
	var wg := RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
	if wg > 0.0:
		t += "  Window GPU %.2f ms\n" % wg
	t += "  Memory: static %.0f MB   video %.0f MB   textures %.0f MB   buffers %.0f MB\n" % [Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0]
	t += "  Objects %d   nodes %d   orphan nodes %d   resources %d\n" % [Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)]
	if cs != null and _in_mission() and cs.get("_prof_live"):
		var acc = cs.get("_live_acc")
		var nf := maxi(int(cs.get("_live_frames")), 1)
		if acc is Dictionary and not acc.is_empty():
			var keys: Array = acc.keys()
			keys.sort_custom(func(a, b): return acc[a] > acc[b])
			var parts: Array = []
			for k in keys.slice(0, 10):
				parts.append("%s %.2f" % [k, acc[k] / 1000.0 / nf])
			t += "  Mission sections (ms per frame, the last half second): %s\n" % "  ".join(parts)
	elif _in_mission():
		t += "  (Per-section ms: set SETTINGS > FPS COUNTER to DETAILED.)\n"
	return t


func _hitch_where(mt: float) -> String:
	if mt <= -3.5:
		return " (scene change)"
	if mt <= -2.5:
		return " (the bug note itself)"
	if mt <= -1.5:
		return " (loading)"
	return ""


func _t_events() -> String:
	var ev := EventLog.recent(EVENT_S, EVENT_MIN)
	if ev.is_empty():
		return "  (none)\n"
	var now := Time.get_ticks_msec()
	var t := ""
	for e in ev:
		var ago := (now - int(e["t"])) / 1000.0
		var mt := float(e["mt"])
		var when := "-%5.1f s" % ago
		when += ("  T+%s" % _clock(mt)) if mt >= 0.0 else "         "
		var cat: int = e["cat"]
		var a: String = e["a"]
		var b: String = e["b"]
		var line := ""
		if cat == EventLog.RADIO:
			var who := String(Radio.speaker_info(a).get("name", a)) if a != "" else "?"
			line = "%s (%s): %s   [%s]" % [who, a, String(e["c"]).replace("\n", " / "), b]
		elif cat == EventLog.KILL:
			line = "%d BETA killed (all pilots)%s, total %d" % [int(e["v"]), (" over %.1f s" % ((int(e["te"]) - int(e["t"])) / 1000.0)) if int(e["n"]) > 1 else "", int(e["v2"])]
		elif cat == EventLog.DAMAGE:
			line = "you took %.0f on %s from %s%s, now %d%%" % [float(e["v"]), a, b if b != "" else "?", (" (%d hits)" % int(e["n"])) if int(e["n"]) > 1 else "", roundi(float(e["v2"]) * 100.0)]
		elif cat == EventLog.DEATH:
			line = "%s: %s%s" % [a, b if b != "" else "dead", ("  (" + String(e["c"]) + ")") if String(e["c"]) != "" else ""]
		elif cat == EventLog.MODE:
			line = ("%s  (was %s)" % [a, b]) if b != "" else a
		elif cat == EventLog.KEY:
			line = "%s%s%s" % [a, ("  " + b) if b != "" else "", (" x%d" % int(e["n"])) if int(e["n"]) > 1 else ""]
		elif cat == EventLog.WARN:
			line = "%s %s%s" % [a, b, (" (%d)" % int(e["v"])) if float(e["v"]) > 0.0 else ""]
		else:
			line = a + (("  " + b) if b != "" else "")
		t += "  %s  %-9s %s\n" % [when, EventLog.CAT_NAMES[cat], line]
	return t


func _t_errors() -> String:
	var errs := Crash.captured_errors()
	if errs.is_empty():
		return "  none\n"
	var t := "  %d errors this session; the newest errors and warnings%s:\n" % [Crash.error_count, " (20 of them)" if errs.size() > 20 else ""]
	for e in errs.slice(-20):
		t += "  " + String(e).replace("\n", "\n    ").left(600) + "\n"
	return t


func _brief(v, cap := 240) -> String:
	if v == null:
		return "-"
	if v is Dictionary:
		var parts: Array = []
		var rx := _rx(SECRET_KEY)
		for k in v:
			if rx.search(str(k)) != null:
				continue
			var x = v[k]
			parts.append("%s=%s" % [k, _brief(x, 60) if (x is Dictionary or x is Array) else str(_js(x))])
		return ("{" + ", ".join(parts) + "}").left(cap)
	return str(_js(v)).left(cap)


func _ft(v) -> String:
	return "none" if v == null or is_inf(float(v)) else "%.0f m" % float(v)


## World heading of a direction: 0 north (-z), 90 east (+x) (as the HUD's compass).
func _hdg(v: Vector3) -> float:
	return fposmod(rad_to_deg(atan2(v.x, -v.z)), 360.0)


func _compass(deg: float) -> String:
	return ["N", "NE", "E", "SE", "S", "SW", "W", "NW"][int(roundf(deg / 45.0)) % 8]


## "1.24 km at 245 (SW), 30 m below"
func _rel(from: Vector3, to: Vector3) -> String:
	var d := to - from
	var flat := Vector2(d.x, d.z).length()
	var h := _hdg(d)
	var dist := ("%.2f km" % (flat / 1000.0)) if flat >= 1000.0 else ("%.0f m" % flat)
	var up := ""
	if absf(d.y) >= 5.0:
		up = ", %.0f m %s" % [absf(d.y), "above" if d.y > 0.0 else "below"]
	return "%s at %03d (%s)%s" % [dist, roundi(h) % 360, _compass(h), up]


## One file to send: <folder>.zip beside the folder.
var _pack_task := -1


## (a worker, or inline) The screenshot's PNG, then the zip of the folder.
func _pack(img: Image, out: String) -> void:
	if img != null and img.save_png(out.path_join("screenshot.png")) != OK:
		push_warning("BUGNOTE couldn't save the screenshot")
	_zip(out)


## Is the last report's screenshot still being written?
func packing() -> bool:
	return _pack_task >= 0 and not WorkerThreadPool.is_task_completed(_pack_task)


func _exit_tree() -> void:
	if _pack_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_pack_task)
		_pack_task = -1


func _zip(folder: String) -> String:
	var zp := folder + ".zip"
	var z := ZIPPacker.new()
	if z.open(ProjectSettings.globalize_path(zp)) != OK:
		push_warning("BUGNOTE can't write the zip")
		return ""
	var base := folder.get_file()
	for fn in DirAccess.get_files_at(ProjectSettings.globalize_path(folder)):
		var data := FileAccess.get_file_as_bytes(folder.path_join(fn))
		z.start_file(base + "/" + fn)
		z.write_file(data)
		z.close_file()
	z.close()
	return zp


func _prune() -> void:
	var g := ProjectSettings.globalize_path(dir)
	var ds := Array(DirAccess.get_directories_at(g)).filter(func(d): return String(d).length() >= 15 and String(d)[8] == "_" and String(d).left(8).is_valid_int())  # (only the reports' own: it's the player's folder too)
	ds.sort()
	while ds.size() > KEEP:
		var old: String = ds.pop_front()
		Crash._remove_dir(g.path_join(old))
		DirAccess.remove_absolute(g.path_join(old + ".zip"))


# ---- privacy ----

## Every secret value this PC holds that could turn up: Crash's registered secrets, the settings
## file's secret-looking values, the key environment variables.
func _secret_values() -> Array:
	var out: Array = []
	for e in KEY_ENVS:
		out.append(OS.get_environment(e))
	var cf := ConfigFile.new()
	if cf.load(Game._settings_file) == OK:
		var rx := _rx(SECRET_KEY)
		for s in cf.get_sections():
			for k in cf.get_section_keys(s):
				if rx.search(k) != null:
					out.append(str(cf.get_value(s, k, "")))
	return out.filter(func(v): return String(v).strip_edges().length() >= 4).map(func(v): return String(v).strip_edges())


## Scrubs keys, tokens, passwords, IP addresses and the home folder out of `t`.
func redact(t: String, secrets: Array = []) -> String:
	t = Crash.redact(t)
	for s in secrets:
		t = t.replace(s, "[REDACTED]")
	t = _home(t)
	for pat in [
			"sk-or-[A-Za-z0-9_\\-]{6,}",  # OpenRouter
			"\\bsk[-_][A-Za-z0-9_\\-]{16,}",  # OpenAI / ElevenLabs style
			"\\b[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\\b",  # UUID (DuckDNS tokens)
			"\\b[0-9a-fA-F]{32,}\\b",  # long hex
			"(?<![A-Za-z0-9+_\\-])(?=[A-Za-z0-9+_\\-]*[0-9])(?=[A-Za-z0-9+_\\-]*[A-Z])(?=[A-Za-z0-9+_\\-]*[a-z])[A-Za-z0-9+_\\-]{32,}={0,2}",  # base64-ish
		]:
		t = _rx(pat).sub(t, "[REDACTED]", true)
	t = _rx("(?i)\\b(api[_-]?key|token|password|passwd|secret)(\"?\\s*[:=]\\s*\"?)([^\\s\"',;]{3,})").sub(t, "$1$2[REDACTED]", true)
	t = _rx("(?i)\\b[a-z0-9\\-]+\\.duckdns\\.org\\b").sub(t, "[HOST]", true)  # (a host's home address by name)
	t = _rx("(?i)(?<![0-9a-z:])(?:[0-9a-f]{1,4}:){5,7}[0-9a-f]{1,4}(?![0-9a-z:])").sub(t, "[IP]", true)  # IPv6, whole
	t = _rx("(?i)(?<![0-9a-z:])[0-9a-f]{1,4}(?::[0-9a-f]{1,4}){1,6}::(?:[0-9a-f]{1,4}(?::[0-9a-f]{1,4})*)?").sub(t, "[IP]", true)  # IPv6, shortened
	t = _rx("\\b(?!127\\.0\\.0\\.1\\b)(?!0\\.0\\.0\\.0\\b)(?:\\d{1,3}\\.){3}\\d{1,3}\\b").sub(t, "[IP]", true)
	return t


## The user's home folder -> <HOME> (a friend's Windows user name stays theirs).
func _home(t: String) -> String:
	for h in [OS.get_environment("USERPROFILE"), OS.get_environment("HOME")]:
		h = String(h).strip_edges()
		if h.length() > 3:
			t = t.replace(h, "<HOME>").replace(h.replace("\\", "/"), "<HOME>").replace(h.replace("\\", "\\\\"), "<HOME>")
	t = _rx("(?i)\\b[A-Z]:(?:\\\\\\\\|\\\\|/)+Users(?:\\\\\\\\|\\\\|/)+[^\\\\/\"'\\s]+").sub(t, "<HOME>", true)
	t = _rx("(?<![A-Za-z0-9])/(?:home|Users)/[^/\"'\\s]+").sub(t, "<HOME>", true)
	return t


func _rx(p: String) -> RegEx:
	if not _re_cache.has(p):
		var r := RegEx.new()
		r.compile(p)
		_re_cache[p] = r
	return _re_cache[p]


# ---- the snapshot (best-effort: each section on its own) ----

func _snapshot() -> Dictionary:
	var s := {"time": _pressed_at, "version": Version.full(), "build": Version.build(), "terrain": Terrain.loaded_version, "scene": _where(),
		"paused_by_note": paused_by_me, "was_paused": _was_paused}
	_section(s, "net", _net)
	_section(s, "settings", _settings)
	_section(s, "perf", _perf)
	var cs := get_tree().current_scene
	if _in_mission():
		_section(s, "mission", func(): return _mission(cs))
		_section(s, "player", func(): return _player(cs))
		_section(s, "wing", func(): return _wing())
		_section(s, "beta", func(): return _beta(cs))
		_section(s, "story", func(): return _story(cs))
		_section(s, "lasers", func(): return _lasers(cs))
		_section(s, "radio", func(): return _radio())
	elif cs != null and cs.scene_file_path.ends_with("lounge.tscn"):
		_section(s, "lounge", func(): return _lounge(cs))
	elif cs != null and cs.scene_file_path.ends_with("chibi_lobby.tscn") and cs.has_method("bug_state"):
		_section(s, "iso", func(): return cs.bug_state())
	return s


func _section(s: Dictionary, name: String, f: Callable) -> void:
	var v = f.call()  # (a script error in one section leaves it null; the rest still save)
	s[name] = _js(v) if v != null else "(unavailable)"


func _net() -> Dictionary:
	var d := {"online": Net.online(), "role": Net.role if Net.online() else "solo", "slot": Net.my_slot, "pilots": Net.roster.size(),
		"local_sortie": Net.local_sortie}
	if Net.online():
		d["ping_ms"] = roundi(Net.rtt_s() * 1000.0)
		var who := {}
		for sl in Net.roster:
			who[str(sl)] = String(Net.roster[sl].get("name", ""))  # (slot and callsign only: no addresses)
		d["roster"] = who
	return d


func _settings() -> Dictionary:
	var d := {"quality": Game.quality, "gfx": Game.gfx_sel, "subs": Game.subs, "volume": Game.master_volume,
		"flight_plan": Game.flight_plan, "max_fps": Engine.max_fps, "vsync": DisplayServer.window_get_vsync_mode(),
		"window": str(get_window().size), "fps_counter": Game.fps_counter != null and Game.fps_counter.visible,
		"game": Game.settings}
	return d


func _perf() -> Dictionary:
	var d := {"fps": Engine.get_frames_per_second(), "process_ms": Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		"physics_ms": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		"draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"objects": Performance.get_monitor(Performance.OBJECT_COUNT), "static_mem_mb": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0}
	var fc = Game.fps_counter
	if fc != null and is_instance_valid(fc):
		d["counter"] = String(fc.get("_label").text) if fc.get("_label") != null else ""
	return d


func _mission(m: Node) -> Dictionary:
	var d := {"id": Game.mission_id, "mission_t": m.get("mission_t"), "kills": m.get("kills"), "debug_flight": Game.debug_flight,
		"flight_callsign": Game.flight_callsign, "weapons_hold": WeaponsOrder.hold, "debug_scene": DebugScenes.current}
	var r: Dictionary = SortieGen.rolls.get(Game.mission_id, {})
	for k in ["type", "seed", "tier", "grade", "zone", "threat"]:
		if r.has(k):
			d[k] = r[k]
	if r.has("picks"):
		d["picks"] = SortieGen.picks_string(r)
	if not Game.sortie_live.is_empty():
		d["sortie_live"] = Game.sortie_live
	d["revealed"] = Game.sortie_revealed
	return d


func _player(m: Node) -> Dictionary:
	var p = m.get("player")
	if p == null or not is_instance_valid(p):
		return {}
	var d := _pick(p, ["slot", "pos", "vel", "yaw", "stance", "noe", "hover", "hover_assist", "landing", "haf", "grounded", "agl",
		"propellant", "heat", "overheated", "boosting", "throttle", "cruise", "alive", "cause", "phase", "dismounted", "downed",
		"pinned", "latched", "jump_lost", "stun_t", "parts", "input_enabled", "formation"])
	d["speed_kmh"] = (p.vel as Vector3).length() * 3.6
	d["mode"] = Hud.mode_text(p)
	var w = m.get("weapons")
	if w != null and is_instance_valid(w):
		d["weapons"] = _pick(w, ["loadout_name", "use_pintles", "safe", "guns", "pintle_lock", "arms_lock"])
	return d


func _wing() -> Array:
	var out: Array = []
	for w in Game.wing:
		if w == null or not is_instance_valid(w):
			continue
		var d := _pick(w, ["slot", "callsign", "pos", "vel", "alive", "phase", "parts", "propellant", "ammo", "spare_mags", "latched",
			"downed", "pinned", "jump_lost", "panic", "stress", "noe", "haf", "iff_block", "story_alt", "fight_hover", "cause"])
		d["kind"] = w.get_script().get_global_name() if w.get_script() != null else w.get_class()
		var g := PilotGen.flying(int(w.get("slot"))) if w.get("slot") != null else {}
		if not g.is_empty():
			d["pilot"] = {"name": g.get("name", ""), "callsign": g.get("callsign", ""), "class": g.get("class", g.get("rank", "")), "rank": g.get("rank", "")}
		out.append(d)
	return out


func _beta(m: Node) -> Dictionary:
	var sw = m.get("swarm")
	if sw == null or not is_instance_valid(sw):
		return {}
	var p = m.get("player")
	var me: Vector3 = p.pos if p != null and is_instance_valid(p) else Vector3.ZERO
	var my_slot: int = int(p.slot) if p != null and is_instance_valid(p) else 0
	# By id, NEVER the creature itself as a key: a creature points at its chunk (c["ch"]) and the
	# chunk lists its creatures, so hashing one walks that loop (2^100 steps: Godot's recursion cap
	# is a depth, not a count). With BETA clinging on, Delete froze the game for good, flooding
	# "Max recursion reached" until it ran out of memory (2026-10-18, the last stand).
	var latched_ids := {}
	for c in (sw.latched as Dictionary).get(my_slot, []):
		if c is Dictionary:
			latched_ids[int(c.get("id", -1))] = true
	var counts := {}
	var near: Array = []
	for c in sw.creatures:
		if not Swarm.balive_or(c, false):
			continue
		var k := String(Swarm.bkind_or(c, "?"))
		counts[k] = int(counts.get(k, 0)) + 1
		var dist := me.distance_to(Swarm.bpos_or(c, Vector3.ZERO))
		if dist < 800.0:
			near.append([dist, c])
	near.sort_custom(func(a, b): return a[0] < b[0])
	var nl: Array = []
	for e in near.slice(0, 16):
		var c: Dictionary = e[1]
		nl.append({"kind": Swarm.bkind_or(c, "?"), "pos": Swarm.bpos_or(c, null), "dist": e[0], "hp": Swarm.bhp_or(c, null), "detached": Swarm.bdet_or(c, null),
			"engaged": c.get("engaged"), "latched_on_me": latched_ids.has(int(c.get("id", -1))), "blob": Swarm.bblob_or(c, null) if Swarm.bblob_or(c, null) is int else null})
	var lat := {}
	for sl in sw.latched:
		lat[str(sl)] = (sw.latched[sl] as Array).size()
	var out := {"alive_by_kind": counts, "groups": sw.blobs.size(), "awake": sw.awake_count(), "latched_by_slot": lat, "nearest": nl}
	var swt = sw.get("stall_watch")
	if swt != null:
		out["stalls"] = swt.active_list()  # (the stall watch's stuck BETA at the report: scripts/stall_watch.gd)
		out["stall_counts"] = swt.counts
	return out


func _story(m: Node) -> Dictionary:
	var st = m.get("story")
	var d := {}
	var hud = m.get("hud")
	if hud != null and is_instance_valid(hud):
		d["marker"] = _pick(hud, ["marker_kind", "marker_r", "marker_unit"])
	if st == null or not is_instance_valid(st):
		return d
	var b: Dictionary = st.beat if st.beat is Dictionary else {}
	d["beat"] = String(b.get("id", ""))
	d["beat_t"] = st.beat_t
	for k in ["objective", "waypoint", "marker", "marker_label", "lead", "arrive", "until", "next", "flightplan"]:
		if b.has(k):
			d["beat_" + k] = b[k]
	d["detour"] = st.detour
	d["ending"] = st.ending
	d["timer"] = st.timer
	d["cue_index"] = st.get("_cue_i")
	d["cues_in_beat"] = (b.get("cues", []) as Array).size() if b.get("cues") is Array else 0
	d["queued_lines"] = st.get("_queue")
	d["lead_mode"] = st.get("_lead_mode")
	d["order"] = st.order
	return d


func _lasers(m: Node) -> Dictionary:
	var l = m.get("lasers")
	if l == null or not is_instance_valid(l):
		return {}
	var d := _pick(l, ["ceiling", "margin", "burn", "burn_margin", "ceil_src", "ceil_label", "ops_ceiling", "ops_on", "confirm_all",
		"level", "adv", "in_sight", "seen_by", "charge", "blind", "charge_scale", "reprieves"])
	d["sites"] = (l.sites as Array).size()
	return d


func _radio() -> Dictionary:
	var r = Game.radio
	if r == null or not is_instance_valid(r):
		return {}
	var rec: Array = []
	for ln in (r.history as Array).slice(-10):
		rec.append({"id": ln[0], "speaker": ln[1], "text": ln[2], "t": ln[3] if ln.size() > 3 else null})
	return {"t": r.t, "current": r.current[0] if not (r.current as Array).is_empty() else "", "queued": (r.queue as Array).map(func(q): return q[0]),
		"recent": rec, "crisis": r.crisis, "mourning": r.mourning, "story_only": r.story_only}


func _lounge(l: Node) -> Dictionary:
	var me: Vector2 = l.get("pos") if l.get("pos") is Vector2 else Vector2.ZERO
	var d := _pick(l, ["area", "pos", "sitting", "is_ready", "primed", "leader", "briefing_done"])
	var panel = l.get("panel")
	d["panel"] = (panel.get_script().get_global_name() if panel.get_script() != null else panel.get_class()) if panel != null and is_instance_valid(panel) else ""
	var who := {}  # sprite -> who it is (the ones the lounge names)
	for k in ["me", "officer"]:
		var n = l.get(k)
		if n is Object and is_instance_valid(n):
			who[n.get_instance_id()] = "me (%s)" % String(Pilots.me.get("callsign", "")) if k == "me" else k
	var od0 = l.get("others")
	if od0 is Dictionary:
		for sl in od0:
			var spr = (od0[sl] as Dictionary).get("spr")
			if spr is Object and is_instance_valid(spr):
				who[spr.get_instance_id()] = "pilot slot %s (%s)" % [sl, String((od0[sl] as Dictionary).get("data", {}).get("callsign", "")) if (od0[sl] as Dictionary).get("data") is Dictionary else ""]
	var near: Array = []
	var world = l.get("world")
	if world != null and is_instance_valid(world):
		for c in world.get_children():
			if c is Node2D and c.visible:
				var dist := me.distance_to(c.position)
				if dist < 260.0:
					near.append({"who": who.get(c.get_instance_id(), ""), "name": String(c.name), "kind": c.get_script().get_global_name() if c.get_script() != null else c.get_class(),
						"pos": c.position, "dist": dist})
	near.sort_custom(func(a, b): return a["dist"] < b["dist"])
	d["near"] = near.slice(0, 16)
	var terms := {}
	for k in ["tsf_console", "watch_console", "cards_prop"]:  # (the ones that are nodes of their own)
		var n = l.get(k)
		if n is Node2D and is_instance_valid(n) and n.is_inside_tree() and n.is_visible_in_tree():
			terms[k] = {"pos": n.position, "dist": me.distance_to(n.position)}
	# The lobby build (H3c): the rest are part of the room art, placed from the layout (LobbyLayout): their use points.
	var maps = l.get("MAPS")
	var ar = l.get("area")
	if maps is Dictionary and ar is String and (maps as Dictionary).has(ar):
		var m: Dictionary = maps[ar]
		for k in ["board", "watch", "archive", "computer", "wardrobe", "jukebox", "peep", "cards", "pool", "terminal", "desk", "wall", "recruit"]:
			var pt = m.get(k)
			if pt is Vector2 and pt != Vector2.INF:
				terms[{"peep": "peepmaster", "wardrobe": "wardrobe_prop"}.get(k, k)] = {"pos": pt, "dist": me.distance_to(pt)}
	d["terminals"] = terms
	var others := {}
	var o = l.get("others")
	if o is Dictionary:
		for sl in o:
			var od: Dictionary = o[sl]
			others[str(sl)] = {"area": od.get("area", ""), "room": od.get("room", ""), "sitting": od.get("sitting", false)}
	d["others"] = others
	return d


func _pick(o: Object, keys: Array) -> Dictionary:
	var d := {}
	for k in keys:
		var v = o.get(k)
		if v != null:
			d[k] = v
	return d


## JSON-friendly, compact, capped (and never a secret-looking key).
func _js(v, depth := 0):
	match typeof(v):
		TYPE_NIL, TYPE_BOOL, TYPE_INT:
			return v
		TYPE_FLOAT:
			return str(v) if is_inf(v) or is_nan(v) else snappedf(v, 0.01)
		TYPE_STRING, TYPE_STRING_NAME, TYPE_NODE_PATH:
			return String(v).left(600)
		TYPE_VECTOR3, TYPE_VECTOR3I:
			return [snappedf(v.x, 0.1), snappedf(v.y, 0.1), snappedf(v.z, 0.1)]
		TYPE_VECTOR2, TYPE_VECTOR2I:
			return [snappedf(v.x, 0.1), snappedf(v.y, 0.1)]
		TYPE_DICTIONARY:
			if depth > 5:
				return "{...}"
			var out := {}
			var rx := _rx(SECRET_KEY)
			for k in v:
				if rx.search(str(k)) != null:
					continue  # (settings secrets never go in)
				if out.size() >= 80:
					out["..."] = "%d more" % (v.size() - 80)
					break
				out[str(k)] = _js(v[k], depth + 1)
			return out
		TYPE_OBJECT:
			if not is_instance_valid(v):
				return "(freed)"
			return "<%s>" % (v.get_script().get_global_name() if v.get_script() != null and v.get_script().get_global_name() != "" else v.get_class())
		_:
			if typeof(v) >= TYPE_ARRAY:
				if depth > 5:
					return "[...]"
				var out: Array = []
				for i in mini(v.size(), 40):
					out.append(_js(v[i], depth + 1))
				if v.size() > 40:
					out.append("... %d more" % (v.size() - 40))
				return out
			return str(v).left(300)


# ---- widgets ----

static func _label(t: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", Game.font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


static func _button(t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.add_theme_font_override("font", Game.font)
	b.add_theme_font_size_override("font_size", 16)
	b.focus_mode = Control.FOCUS_ALL
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0, 0, 0, 0)
	normal.border_color = Color(CYAN, 0.35)
	normal.set_border_width_all(1)
	normal.set_content_margin_all(6)
	normal.content_margin_left = 14
	normal.content_margin_right = 14
	var lit := normal.duplicate()
	lit.bg_color = Color(CYAN, 0.13)
	lit.border_color = AMBER
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", lit)
	b.add_theme_stylebox_override("focus", lit)
	b.add_theme_stylebox_override("pressed", lit)
	b.add_theme_color_override("font_color", DIM)
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.93, 0.8))
	b.add_theme_color_override("font_focus_color", Color(1.0, 0.93, 0.8))
	b.pressed.connect(cb)
	return b


func _stamp() -> String:
	var d := Time.get_datetime_dict_from_system()
	return "%04d%02d%02d_%02d%02d%02d" % [d.year, d.month, d.day, d.hour, d.minute, d.second]
