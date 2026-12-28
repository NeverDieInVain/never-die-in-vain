class_name BugQuit
extends CanvasLayer
## CLOSING THE GAME WITH BUG REPORTS SAVED: "You saved 3 bug reports. Send them to the Developer?" SEND AND QUIT (all of them
## in one upload: BugSend), QUIT WITHOUT SENDING (they stay on this PC, never asked about again), CANCEL. The Developer
## 2026-12-11: "when someone goes to close game it asks if they want to upload their report, that way we dont get spammed".
## Every way a player closes the game comes here: the menus' QUIT buttons, the window's X / Alt+F4. No reports saved (or a build
## with nowhere to send them, or the Developer's own runs: BugSend.collects): it just closes.
##
## Couldn't send: TRY AGAIN or QUIT, and the next launch's main menu offers them (BugSend.Banner). QUIT NOW while it sends does
## the same. The game is held meanwhile as under a bug note (BugNote.hold_game).
## Cost: nothing per frame; built on first use. Tests and scripts that call get_tree().quit() are never asked.
## TEST: tools/bug_send_test.py.

const LISTED := 5  # notes shown

static var inst: BugQuit
static var is_open := false

var _then := Callable()  # what closing means here (the pause menu's: the sortie's record first); none: just quit
var _of: Array = []  # the reports' folders
var _sending := false
var _dim: ColorRect
var _win: Window
var _line: Label
var _list: Label
var _what: Label
var _row: HBoxContainer
var _btns := {}  # its text -> the button


static func setup(parent: Node) -> void:
	inst = BugQuit.new()
	inst.name = "BugQuit"
	parent.add_child(inst)  # (under BugNote: PROCESS_MODE_ALWAYS)


func _ready() -> void:
	layer = 127
	BugSend.inst.finished.connect(_sent)
	# The window's X and Alt+F4 ask too, so closing it is ours to do.
	get_tree().auto_accept_quit = false
	get_tree().root.close_requested.connect(func(): BugQuit.leave())


## Close the game, asking first if there are bug reports to send. `then` instead of a plain quit (called once it's settled).
## Asked again while it's asking (the window's X pressed twice): it closes.
static func leave(then := Callable()) -> void:
	if inst == null or is_open or not BugSend.collects() or BugSend.notes().is_empty():
		_quit(then)
		return
	if BugNote.is_open:
		BugNote.inst.close()
	inst._ask(then)


static func _quit(then: Callable) -> void:
	Crash.note_doing("closing the game")
	if then.is_valid():
		then.call()
	else:
		(Engine.get_main_loop() as SceneTree).quit()


func _ask(then: Callable) -> void:
	_build()
	_then = then
	_of = BugSend.notes()
	is_open = true
	BugNote.inst.hold_game()
	var n := _of.size()
	_line.text = "You saved a bug report. Send it to the Developer?" if n == 1 else "You saved %d bug reports. Send them to the Developer?" % n
	var rows := PackedStringArray()
	for f in _of.slice(0, LISTED):
		var t := BugSend.text_of(f).get_slice("\n", 0)
		rows.append("-  " + ("(nothing typed)" if t == "" else (t if t.length() <= 70 else t.left(67) + "...")))
	if n > LISTED:
		rows.append("and %d more" % (n - LISTED))
	_list.text = "\n".join(rows)
	_list.visible = true
	_what.visible = true
	_show_btns(["SEND AND QUIT", "QUIT WITHOUT SENDING", "CANCEL"], "CANCEL")  # (a stray Enter sends nothing and loses nothing)
	LogBatch.out("BUGQUIT asks: %d report(s)" % n)


func send() -> void:
	_sending = true
	_line.text = "Sending..."
	_list.visible = false
	_what.visible = false
	_show_btns(["QUIT NOW"])
	while BugNote.inst.packing():  # (the last report's screenshot is still being written)
		await get_tree().process_frame
	if is_open:
		BugSend.inst.send(_of)


func _sent(of: Array, outcome: int) -> void:
	if not is_open or not _sending or of != _of:
		return
	_sending = false
	if outcome == BugSend.SENT:
		_line.text = "Sent. Thank you!"
		_show_btns([])
		await get_tree().create_timer(1.2).timeout
		if is_open:
			quit_now()
	elif outcome == BugSend.LATER:
		_line.text = "Couldn't send. It'll ask again next time you play."
		_show_btns(["TRY AGAIN", "QUIT"], "QUIT")
	else:
		_line.text = "Couldn't send. Your reports are still saved on this PC."
		_show_btns(["QUIT"], "QUIT")


func drop() -> void:
	BugSend.forget(_of)
	quit_now()


func quit_now() -> void:
	var then := _then
	cancel()
	_quit(then)


## Back to the game.
func cancel() -> void:
	if not is_open:
		return
	is_open = false
	_sending = false
	_then = Callable()
	_win.hide()
	_dim.visible = false
	BugNote.inst.release_game()


func _show_btns(texts: Array, focus := "") -> void:
	for t in _btns:
		_btns[t].visible = t in texts
	_row.visible = not texts.is_empty()
	_dim.visible = true
	_win.reset_size()
	if not _win.visible:
		_win.popup_centered()
	_win.move_to_center()
	_win.grab_focus()
	if focus != "":
		_btns[focus].grab_focus.call_deferred()


func _build() -> void:
	if _win != null:
		return
	_dim = ColorRect.new()
	_dim.color = Color(0.0, 0.01, 0.02, 0.6)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_dim.visible = false
	add_child(_dim)
	_win = Window.new()
	_win.borderless = true
	_win.unresizable = true
	_win.transient = true
	_win.exclusive = true  # (every key goes to it, none to the game)
	_win.wrap_controls = true
	_win.visible = false
	_win.title = "BUG REPORTS"
	add_child(_win)
	var keys := _Keys.new()
	keys.quit = self
	_win.add_child(keys)
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.01, 0.03, 0.05, 0.96)
	sb.border_color = BugNote.AMBER
	sb.set_border_width_all(1)
	sb.border_width_left = 3
	sb.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", sb)
	panel.custom_minimum_size = Vector2(560, 0)
	_win.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	panel.add_child(col)
	col.add_child(BugNote._label("// BUG REPORTS", 17, BugNote.AMBER))
	_line = _text(17, Color(1.0, 0.93, 0.8))
	col.add_child(_line)
	_list = _text(14, BugNote.CYAN)
	col.add_child(_list)
	_what = _text(12, Color(BugNote.DIM, 0.85))
	_what.text = "They go together, through Sentry (a bug report service): your notes, the screenshots, the game's state and log, and your PC's specs. No personal information is collected or sent."
	col.add_child(_what)
	_row = HBoxContainer.new()
	_row.add_theme_constant_override("separation", 10)
	col.add_child(_row)
	for b in [["SEND AND QUIT", send], ["QUIT WITHOUT SENDING", drop], ["CANCEL", cancel], ["TRY AGAIN", send], ["QUIT", quit_now], ["QUIT NOW", quit_now]]:
		_btns[b[0]] = BugNote._button(b[0], b[1])
		_row.add_child(_btns[b[0]])


func _text(size: int, col: Color) -> Label:
	var l := BugNote._label("", size, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(524, 0)
	return l


## Esc: CANCEL, where it's on offer.
class _Keys extends Node:
	var quit: BugQuit

	func _input(e: InputEvent) -> void:
		if BugQuit.is_open and e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			if quit._btns["CANCEL"].visible:
				quit.cancel()
