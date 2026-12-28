extends RefCounted
## MISSION BUILDER > RADIO (own_radio.gd): the mission's CP, speakers of the maker's own, their sounds, and what an own CP says in a recording
## for the game's CP calls. Who says what and when is an event's OWN RADIO LINE (operation_events.gd), which picks from these and can add a
## sound file too. Drawn into the builder's panel as WAVES and EVENTS are.

const Own := preload("res://scripts/custom_missions/own_radio.gd")
var ed  # operation_editor.gd
var menu
var box: VBoxContainer
var speaker := ""  # the one of the maker's speakers that's open
var sound := ""  # the sound that's open
var calls := false  # CP'S CALLS is open
var call_id := ""  # the call that's open there
var busy := false  # a file is being read
var _dialog: FileDialog
var _player: AudioStreamPlayer
var _playing := ""


func _init(editor) -> void:
	ed = editor
	menu = ed.menu


# --- the mission's own ---------------------------------------------------------------------------------

func data() -> Dictionary:
	var r = (ed.doc["changes"] as Dictionary).get("radio")
	return r if r is Dictionary else {}


func speakers() -> Dictionary:
	return data().get("speakers", {})


func sounds() -> Dictionary:
	return ed.doc["sounds"] if ed.doc.get("sounds") is Dictionary else {}


func _part(k: String) -> Dictionary:
	var r: Dictionary = (ed.doc["changes"] as Dictionary).get_or_add("radio", {})
	return r.get_or_add(k, {})


## Nothing left of a part: the file goes back to how it was without it.
func _trim() -> void:
	var ch: Dictionary = ed.doc["changes"]
	if ch.get("radio") is Dictionary:
		for k in ["speakers", "cp_lines"]:
			if ch["radio"].has(k) and (ch["radio"][k] as Dictionary).is_empty():
				ch["radio"].erase(k)
		if ch["radio"].is_empty():
			ch.erase("radio")
	if sounds().is_empty():
		ed.doc.erase("sounds")


func _change(f: Callable, said := "") -> void:
	ed._snap()
	f.call()
	_trim()
	ed._after(said)


## Every OWN RADIO LINE of the mission's.
func lines() -> Array:
	var out := []
	for e in (ed.doc["changes"] as Dictionary).get("events", []):
		for c in (e as Dictionary).get("do", []):
			if c is Array and c.size() > 1 and String(c[0]) == "packsay":
				out.append(c)
	return out


## Who a line can be said by: ["CP", "@<the maker's>"..., "@<ready-made>"...].
func who_list() -> Array:
	return ["CP"] + speakers().keys().map(func(k): return "@" + String(k)) + Own.READY.keys().map(func(k): return "@" + String(k))


func who_name(ref: String) -> String:
	if ref.to_upper() == "CP":
		return "CP" if not data().has("cp") else "CP (%s)" % speakers()[data()["cp"]]["name"]
	if not ref.begins_with("@"):
		return ref
	var id := ref.substr(1)
	return String(speakers()[id]["name"]) if speakers().has(id) else (String(Own.READY[id][3]) if Own.READY.has(id) else "UNKNOWN")


func sound_name(id: String) -> String:
	return Own.clean(String((sounds().get(id, {}) as Dictionary).get("name", "A SOUND")), 60).get_basename().to_upper()


func _used(id: String) -> int:
	return lines().filter(func(c): return Own.sound_of(c) == id).size() + (data().get("cp_lines", {}) as Dictionary).values().count(id)


# --- the page --------------------------------------------------------------------------------------------

func show_in(b: VBoxContainer) -> void:
	box = b
	if not speakers().has(speaker):
		speaker = ""
	if not sounds().has(sound):
		sound = ""
	_words("Make an event that does OWN RADIO LINE (EVENTS) to have someone speak. Here you make your own speakers and bring in your own sounds.")
	box.add_child(ed._gap(8))
	_cp_rows()
	box.add_child(ed._gap(8))
	_speaker_rows()
	box.add_child(ed._gap(8))
	_sound_rows()


func _words(t: String, col = null) -> void:
	box.add_child(ed._wrap(menu._label(t, 13, menu.DIM if col == null else col)))


func _button(t: String, f: Callable, px := 14, tip := "") -> Button:
	var b: Button = menu._button(t, f)
	b.add_theme_font_size_override("font_size", px)
	b.tooltip_text = tip
	box.add_child(b)
	return b


func _item(t: String, on: bool, f: Callable) -> Button:
	var b := _button(t, f, 16)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if on:
		b.add_theme_color_override("font_color", menu.AMBER)
	return b


func _row(caption: String, value: String, step: Callable, tip := "") -> void:
	ed._row_in(box, caption, value, step)
	if tip != "":
		box.get_child(box.get_child_count() - 1).get_child(2).tooltip_text = tip


func _cp_rows() -> void:
	box.add_child(menu._label("THIS MISSION'S CP", 13, menu.AMBER))
	var cp := String(data().get("cp", ""))
	var opts: Array = [""] + speakers().keys()
	_row("CP", String(speakers()[cp]["name"]) if cp != "" else "THE GAME'S CP", func(dir): _change(func():
		var to := String(opts[posmod(opts.find(cp) + dir, opts.size())])
		if to == "":
			data().erase("cp")
		else:
			_part("speakers")
			(ed.doc["changes"]["radio"] as Dictionary)["cp"] = to), "THE GAME'S CP, or one of your speakers.")
	if speakers().is_empty():
		_words("For a CP of your own, make a speaker first.")
	if cp == "":
		return
	var all: Array = ed.events.cp_lines()
	var own: Dictionary = data().get("cp_lines", {})
	_words("Every CP call goes out under this name. The game's CP doesn't speak in this mission, so a call shows as text unless you give it a sound.")
	_button("%s   (%d with a sound)" % ["CLOSE CP'S CALLS" if calls else "CP'S CALLS", own.size()], func(): calls = not calls; call_id = ""; ed._refresh(), 15, "Give CP's own calls a sound each.")
	if not calls:
		return
	for l in all:
		var id := String(l[0])
		var b := _button("“%s”%s" % [l[1], "   [%s]" % sound_name(own[id]) if own.has(id) else ""], func(): call_id = "" if call_id == id else id; ed._refresh(), 13)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if own.has(id) or call_id == id:
			b.add_theme_color_override("font_color", menu.AMBER)
		if call_id == id:
			sound_row(String(own.get(id, "")), func(v):
				if v == "":
					_part("cp_lines").erase(id)
				else:
					_part("cp_lines")[id] = v)


func _speaker_rows() -> void:
	box.add_child(menu._label("YOUR SPEAKERS", 13, menu.AMBER))
	if speakers().is_empty():
		_words("Civilians, police, infantry, tank crews, a TSF pilot, a duty officer and more are ready to pick in an event. Make one here for a name of your own.")
	for k in speakers():
		var id := String(k)
		var b := _item("%s   (%s)" % [speakers()[id]["name"], Own.ROLES[speakers()[id]["role"]][0]], id == speaker, func(): speaker = "" if speaker == id else id; ed._refresh())
		if id == speaker:
			_one_speaker(id, b)
	var nb := _button("NEW SPEAKER", new_speaker, 16, "At most %d." % Own.MAX_SPEAKERS)
	nb.disabled = speakers().size() >= Own.MAX_SPEAKERS


func new_speaker() -> void:
	if speakers().size() >= Own.MAX_SPEAKERS:
		ed.note("At most %d speakers in a mission." % Own.MAX_SPEAKERS)
		return
	var n := 1
	while speakers().has("speaker_%d" % n):
		n += 1
	speaker = "speaker_%d" % n
	_change(func(): _part("speakers")[speaker] = {"name": "SPEAKER %d" % n, "role": "officer", "face": Own.ROLES["officer"][2]})
	if ed.page != "radio":
		ed._page("radio")


func _one_speaker(id: String, head: Button) -> void:
	var s: Dictionary = speakers()[id]
	var put := func(k: String, v): _change(func(): _part("speakers")[id][k] = v)
	_words("NAME")
	var nm: LineEdit = menu._edit(String(s["name"]))
	nm.max_length = Own.NAME_MAX
	nm.placeholder_text = "LT. KAJI"
	var snap := [false]
	nm.text_changed.connect(func(v):
		var to: String = Own.clean(v, Own.NAME_MAX).to_upper()
		if to == "" or not speakers().has(id):
			return
		if not snap[0]:
			ed._snap()
			snap[0] = true
		speakers()[id]["name"] = to
		head.text = "%s   (%s)" % [to, Own.ROLES[speakers()[id]["role"]][0]]
		ed.typed())
	box.add_child(nm)
	var roles: Array = Own.ROLES.keys()
	_row("ROLE", Own.ROLES[s["role"]][0], func(dir):
		var to := String(roles[posmod(roles.find(s["role"]) + dir, roles.size())])
		_change(func():
			var x: Dictionary = _part("speakers")[id]
			if x["face"] == Own.ROLES[x["role"]][2]:
				x["face"] = Own.ROLES[to][2]  # (still the role's own picture: the new role's)
			x["role"] = to), "What colour their name is on the radio.")
	var faces: Array = Own.FACES.keys() + [""]
	var face := String(s.get("face", ""))
	_row("PICTURE", Own.FACES.get(face, "NONE"), func(dir): put.call("face", faces[posmod(faces.find(face) + dir, faces.size())]), "Shown beside what they say.")
	var p := "res://assets/portraits/%s.png" % face
	if face != "" and ResourceLoader.exists(p):
		var t := TextureRect.new()
		t.texture = load(p)
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t.custom_minimum_size = Vector2(84, 84)
		t.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		box.add_child(t)
	_button("REMOVE SPEAKER", func():
		if data().get("cp", "") == id:
			ed.note("%s is this mission's CP. Pick another CP first." % s["name"])
		elif lines().any(func(c): return String(c[1]) == "@" + id):
			ed.note("Some of your events have %s speaking. Change those first (EVENTS)." % s["name"])
		else:
			speaker = ""
			_change(func(): _part("speakers").erase(id)))


func _sound_rows() -> void:
	box.add_child(menu._label("YOUR SOUNDS", 13, menu.AMBER))
	var total := sounds().values().reduce(func(a, s): return a + String(s.get("data", "")).length() * 3 / 4, 0) as int
	if sounds().is_empty():
		_words("WAV or MP3 files, up to %d seconds each. They're saved inside the mission, so whoever you send it to has them." % int(Own.MAX_S))
	for k in sounds():
		var id := String(k)
		var why := Own.usable(ed.doc, id)
		_item("%s   %s" % [sound_name(id), "%.1f s" % float(sounds()[id].get("s", 0.0)) if why == "" else "(%s)" % ("NOT IN THIS FILE" if why == "missing" else "DAMAGED")], id == sound, func(): sound = "" if sound == id else id; ed._refresh())
		if id != sound:
			continue
		var n := _used(id)
		_words("Not used yet. Pick it in an event's OWN RADIO LINE." if n == 0 else ("Used once." if n == 1 else "Used %d times." % n))
		if why == "":
			_button("STOP" if _playing == id else "PLAY", play.bind(id))
		_button("REPLACE IT WITH ANOTHER FILE", func(): pick_file(_replace.bind(id)), 14, "Every line that uses it gets the new one.")
		_button("REMOVE SOUND", func(): _change(_forget.bind(id)), 14, "The lines that use it stay, as text.")
	if not sounds().is_empty():
		_words("%d of %d sounds, %.1f of %d MB." % [sounds().size(), Own.MAX_SOUNDS, total / 1048576.0, Own.MAX_TOTAL / 1048576])
	var ab := _button("READING THE FILE..." if busy else "ADD A SOUND FILE", func(): pick_file(func(id): sound = id), 16, "A WAV or MP3 file, up to %d seconds." % int(Own.MAX_S))
	ab.disabled = busy or sounds().size() >= Own.MAX_SOUNDS


## A SOUND row for a line or a call: the mission's sounds by name, PLAY, and a file straight from this PC. set: given the sound's id, or "".
## more: other things it can be ([[value, name], ...]: a mission pack's own files).
func sound_row(cur: String, put: Callable, more: Array = []) -> void:
	var opts: Array = [""] + sounds().keys() + more.map(func(m): return m[0])
	if not opts.has(cur):
		opts.append(cur)
	var nm := "NONE (TEXT ONLY)" if cur == "" else (sound_name(cur) if Own.is_id(cur) else cur.get_file().get_basename().to_upper())
	for m in more:
		if m[0] == cur:
			nm = m[1]
	_row("SOUND", nm, func(dir): _change(func(): put.call(opts[posmod(opts.find(cur) + dir, opts.size())])), "Without a sound the words show alone.")
	if Own.is_id(cur):
		var why := Own.usable(ed.doc, cur)
		if why == "":
			_button("STOP" if _playing == cur else "PLAY", play.bind(cur))
		else:
			_words("This sound %s. Pick the file again." % ("isn't in this file" if why == "missing" else "is damaged"), menu.AMBER)
	var ab := _button("READING THE FILE..." if busy else "USE A SOUND FILE", func(): pick_file(func(id): put.call(id)), 14, "A WAV or MP3 file from this PC, up to %d seconds." % int(Own.MAX_S))
	ab.disabled = busy


# --- the sounds -------------------------------------------------------------------------------------------

func _forget(id: String) -> void:
	_swap(id, "")
	sounds().erase(id)
	sound = ""


## Every line and call that has this sound has that one ("": none).
func _swap(id: String, to: String) -> void:
	for c in lines():
		if Own.sound_of(c) == id:
			c[3] = Own.LINE + to if to != "" else ""
	var cl: Dictionary = data().get("cp_lines", {})
	for k in cl.keys():
		if cl[k] == id:
			if to == "":
				cl.erase(k)
			else:
				cl[k] = to


func _replace(to: String, id: String) -> void:
	if to != id:
		_swap(id, to)
		sounds().erase(id)
	sound = to


## Windows' own file window. then: called with the new sound's id, as part of the same change (one UNDO).
func pick_file(then: Callable) -> void:
	if busy:
		return
	if _dialog == null:
		_dialog = FileDialog.new()
		_dialog.use_native_dialog = true
		_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		_dialog.filters = PackedStringArray(["*.wav,*.mp3;WAV and MP3 sounds"])
		_dialog.title = "Choose a sound"
		ed.add_child(_dialog)
	for c in _dialog.file_selected.get_connections():
		_dialog.file_selected.disconnect(c["callable"])
	_dialog.file_selected.connect(func(p): bring(p, then))
	_dialog.popup_centered(Vector2i(900, 600))


## A file read on a worker thread (the page stays up), then put in the mission.
func bring(path: String, then: Callable) -> void:
	busy = true
	ed._refresh()
	var got := {}
	var task := WorkerThreadPool.add_task(func(): got.merge(Own.import_file(path)), false, "a mission maker's sound")
	var tree: SceneTree = ed.get_tree()
	var no: int = ed.ops.doc_no
	while not WorkerThreadPool.is_task_completed(task):
		await tree.process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	busy = false
	if not is_instance_valid(ed) or not ed.is_inside_tree():
		return
	if ed.ops.doc_no != no:
		ed._refresh()  # (another mission was opened meanwhile)
		return
	var why := String(got.get("error", ""))
	if why == "" and not sounds().has(got["id"]):
		if sounds().size() >= Own.MAX_SOUNDS:
			why = "A mission holds at most %d sounds." % Own.MAX_SOUNDS
		elif sounds().values().reduce(func(a, s): return a + String(s.get("data", "")).length() * 3 / 4, 0) + String(got["data"]).length() * 3 / 4 > Own.MAX_TOTAL:
			why = "A mission holds at most %d MB of sound (about four minutes). Remove one first." % (Own.MAX_TOTAL / 1048576)
	if why != "":
		ed._refresh()
		ed.note("%s:  %s" % [path.get_file(), why])
		return
	_change(func():
		(ed.doc.get_or_add("sounds", {}) as Dictionary)[got["id"]] = {"name": got["name"], "s": got["s"], "data": got["data"]}
		then.call(got["id"]), "%s is in, %.1f s." % [got["name"], got["s"]])


## Heard as it is in the mission: through the radio, at the level it's brought to. Again: it stops.
func play(id: String) -> void:
	if _player == null:
		_player = AudioStreamPlayer.new()
		ed.add_child(_player)
		_player.finished.connect(func(): _playing = ""; ed._refresh())
	_player.stop()
	if _playing == id or Own.usable(ed.doc, id) != "":
		_playing = ""
		ed._refresh()
		return
	_playing = id
	var s: AudioStreamWAV = Own.make(Marshalls.base64_to_raw(sounds()[id]["data"]))
	_player.stream = s
	_player.bus = Radio.mic_bus(Own.MIC)
	_player.volume_db = clampf(Own.LEVEL - Own.level(s), Own.GAIN[0], Own.GAIN[1])
	_player.play()
	ed._refresh()


## Esc: the innermost thing that's open shuts. False: nothing was.
func shut() -> bool:
	for k in ["call_id", "calls", "speaker", "sound"]:
		if get(k):
			set(k, false if k == "calls" else "")
			return true
	return false


func stop() -> void:
	if _player != null:
		_player.stop()
	_playing = ""
