extends Node
## The MISSION BUILDER's RADIO page and OWN RADIO LINE rows, driven as a maker would: speakers, a CP, sounds from files, events, undo,
## SAVE, COPY AS TEXT, open again. --or-shots=<dir>: pictures of it (windowed).

const Own := preload("res://scripts/custom_missions/own_radio.gd")
var dir := ""
var args := {}
var bad := 0
var shots := ""
var size := Vector2i(1280, 720)


func ok(cond: bool, what: String) -> void:
	bad += 0 if cond else 1
	print("OWNRADIO TEST %s  %s" % ["ok" if cond else "WRONG", what])


func _ready() -> void:
	shots = String(args.get("--or-shots", ""))
	get_tree().change_scene_to_file("res://menu.tscn")
	_run()


func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _page():
	for n in get_tree().root.find_children("*", "", true, false):
		if n.get_script() != null and n.get_script().resource_path.ends_with("operations_page.gd"):
			return n
	return null


func shot(n: String) -> void:
	await wait(0.4)
	if shots != "":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [shots, n])
		print("OWNRADIO SHOT %s.png" % n)


## The button in the panel that says this, pressed.
func press(ed, t: String) -> bool:
	for b in ed.sel_box.find_children("*", "Button", true, false):
		if b.text.begins_with(t) and b.is_visible_in_tree() and not b.disabled:
			b.pressed.emit()
			return true
	ok(false, "no button '%s'" % t)
	return false


## A row's ">" pressed.
func next(ed, caption: String) -> void:
	for l in ed.sel_box.find_children("*", "Label", true, false):
		if l.text == caption and l.get_parent() is HBoxContainer:
			l.get_parent().get_child(3).pressed.emit()
			return
	ok(false, "no row '%s'" % caption)


func bring(ed, f: String, then: Callable) -> void:
	await ed.radio.bring(dir + "/files/" + f, then)
	await wait(0.1)


func _run() -> void:
	await wait(4.0)
	var p = _page()
	p.open()
	await wait(1.0)
	var ed = p.desk
	p._replace(p._fresh("open_kitayama", "kitayama"), "")
	p._accept(p._fresh("open_kitayama", "kitayama"), "")
	await wait(1.0)
	var clean_doc: Dictionary = p.doc.duplicate(true)
	ed._tab("radio")
	await shot("builder_radio_empty")
	ok(not p.doc.changes.has("radio") and p.doc == clean_doc, "looking at the page changes nothing")
	press(ed, "NEW SPEAKER")
	await wait(0.2)
	var nm: LineEdit = ed.sel_box.find_children("*", "LineEdit", true, false)[0]
	nm.text = "Lt. Kaji [b]"
	nm.text_changed.emit(nm.text)
	ok(ed.radio.speakers()["speaker_1"]["name"] == "LT. KAJI (B)", "a name's cleaned: " + ed.radio.speakers()["speaker_1"]["name"])
	nm.text = "Lt. Kaji"
	nm.text_changed.emit(nm.text)
	next(ed, "ROLE")
	await wait(0.1)
	next(ed, "CP")
	await wait(0.1)
	ok(p.doc.changes.radio.cp == "speaker_1", "the CP is LT. KAJI")
	await shot("builder_radio_speaker")
	await bring(ed, "text.mp3", func(_id): ok(false, "a text file came in"))
	ok(ed.status_l.text.contains("isn't a WAV or MP3") and not p.doc.has("sounds"), "a file that isn't one: " + ed.status_l.text)
	await shot("builder_radio_bad_file")
	await bring(ed, "game.mp3", func(id): ed.radio.sound = id)
	ok(p.doc.sounds.size() == 1, "an MP3 is in")
	press(ed, "PLAY")
	await wait(0.3)
	ok(ed.radio._player.playing, "PLAY plays it")
	press(ed, "STOP")
	press(ed, "CP'S CALLS")
	await wait(0.2)
	ed.radio.call_id = "cp_op_hold_position"
	ed._refresh()
	await bring(ed, "tone16.wav", func(id): ed.radio._part("cp_lines")["cp_op_hold_position"] = id)
	ed.sel_scroll.scroll_vertical = 0
	await shot("builder_radio_cp_calls")
	ok(p.doc.changes.radio.cp_lines.size() == 1, "a CP call has a sound")
	press(ed, "CLOSE CP'S CALLS")
	await wait(0.2)
	ed.sel_scroll.scroll_vertical = 2000
	await shot("builder_radio_sounds")
	ed._tab("events")
	ed.events.new_at(60)
	await wait(0.2)
	ed._snap()
	ed.events.list()[0]["do"] = [ed.events._act_of("packsay")]
	ed._after()
	await wait(0.2)
	var tx: TextEdit = ed.sel_box.find_children("*", "TextEdit", true, false)[0]
	tx.text = "This is Kaji. The bridge at Kitayama is still full of people.\nHold the BETA off it until the last bus is over, whatever it takes. Kaji out."
	tx.text_changed.emit()
	ok(not String(ed.events.list()[0]["do"][0][2]).contains("\n") and ed.events.list()[0]["do"][0][2].begins_with("This is Kaji."), "the words are in as they're typed")
	next(ed, "SOUND")
	await wait(0.2)
	ok(Own.sound_of(ed.events.list()[0]["do"][0]) != "", "SOUND picks one")
	await shot("builder_event_line")
	next(ed, "WHO SPEAKS")
	await wait(0.1)
	next(ed, "WHO SPEAKS")
	await wait(0.2)
	ok(ed.events.list()[0]["do"][0][1] == "@civ_man", "WHO SPEAKS: CP, the maker's, then the ready-made: " + ed.events.list()[0]["do"][0][1])
	await shot("builder_event_line_civilian")
	var had: Dictionary = p.doc.duplicate(true)
	ed.radio.sound = p.doc.sounds.keys()[0]
	ed._tab("radio")
	press(ed, "REMOVE SOUND")
	ok(p.doc.sounds.size() == 1, "REMOVE SOUND")
	ed._undo()
	ok(p.doc.sounds == had.sounds and p.doc.changes == had.changes, "UNDO brings it back, data and all")
	press(ed, "REMOVE SPEAKER")
	ok(ed.radio.speakers().size() == 1, "the CP can't be removed: " + ed.status_l.text)
	ed._tab("test")
	await shot("builder_test")
	p.doc.title = "OWN RADIO PAGE"
	p.edit_name.text = p.doc.title
	p._save()
	ok(p.source.begins_with("user://operations/") and p.doc == p.saved, "SAVE: " + p.source)
	var again: Dictionary = p.Ops.load_doc(p.source)
	ok(again == p.doc and again.sounds.size() == 2, "opened again the same")
	p._copy()
	await wait(0.2)
	print("    ", p.note.text)
	ok(p.note.text.contains("without your sounds"), "COPY AS TEXT says the sounds stay")
	ed._go_to(ed.undos, ed.redos)
	while not ed.undos.is_empty():
		ed._undo()
	ok(not p.doc.changes.has("radio") and not p.doc.has("sounds"), "all undone: the file's as it was without any")
	print("OWNRADIO PAGE: %s" % ("PASS" if bad == 0 else "FAIL (%d)" % bad))
	get_tree().quit(1 if bad else 0)
