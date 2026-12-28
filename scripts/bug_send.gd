class_name BugSend
extends Node
## SENDING BUG REPORTS: the Delete key's (scripts/bug_note.gd) to the Developer's Sentry project, ALL IN ONE UPLOAD, when the
## game closes and the player says yes (scripts/bug_quit.gd; the Developer 2026-12-11: "rather than every bug is sent as one,
## they get batched ... that way we dont get spammed"). No SDK: one HTTPS POST of a Sentry "envelope" (one feedback item + every
## report's files), so the game knows whether it arrived (HTTP 200) and the release build needs no extra DLLs.
##   Format: https://develop.sentry.dev/sdk/telemetry/feedbacks/  and  /sdk/foundations/envelopes/
##
## What goes: the typed notes (the feedback's message), each folder's note.txt / state.json / log_tail.txt as BugNote wrote
## them (already redacted: keys, IPs, the Windows user name), the screenshots (if ticked) as JPEGs at most SHOT_W wide, and
## a few tags (version, mission, GPU...). Several reports: the files are numbered as in the message ("screenshot-2.jpg").
## Sentry's server sees the sender's IP as any website does; we never put it in.
##
## Crash reports go the same way: after a session that ended unexpectedly the main menu has SEND REPORT under its crash line
## (CrashOffer). The report Crash wrote (scripts/crash.gd), scrubbed like a bug note, as an error on Sentry's Issues page
## ("Crash: <mission>"), so it emails the Developer; a bug note goes to its Feedback page.
##
## Off until DSN is filled in: no button, no request, the window says what it always said. The DSN is safe to ship (it can
## only add reports, never read them). It lives HERE and not in data/: mods can replace data files, and one that did could
## have quietly sent players' reports to somebody else.
##
## Outbox: SAVE writes user://bug_outbox/<report>.json (an exported build: collects()); it goes when the report has arrived,
## or the player closes the game without sending. Whatever is left (no internet, a crash, closed mid-send) is offered on the
## next launch's main menu (Banner): never sent unasked.
## Cost: nothing per frame; the JPEG and the gzip are made on a worker, the request runs on its own thread.
##
## Tests and tools (any user argument) never reach the real project: they send nowhere unless told
##   --bugsend-dsn=http://key@127.0.0.1:PORT/1   (tools/bug_send_test.py: a stand-in server on this PC).

## The Developer's Sentry project (Settings > Client Keys). "" = sending is off.
const DSN := ""

const CLIENT := "ndiv.bugnote/1.0"
const MAX_SENDS := 10  # a launch
const MAX_TEXT := 4000  # Sentry refuses a message over 4096 characters (the whole note is in note.txt)
const MAX_TEXT_BYTES := 6000  # and over 8 KB of feedback fields
const KEEP_DAYS := 25.0  # unsent reports older than this are let go (Sentry takes nothing older than 30 days)
const SHOT_W := 1920
const SHOT_Q := 0.85
const REPORT_HEAD := 20000  # characters of a crash report: its start and its end (an error flood once made one 600 KB)
const REPORT_TAIL := 100000
const MAX_FILES := 15 * 1024 * 1024  # bytes of files in one upload (Sentry takes 20 MB): the pictures that don't fit stay behind
const TIMEOUT := 90.0  # s, a whole upload

enum { SENT, LATER, REFUSED }  # arrived / couldn't reach it, worth trying again / it said no, trying again won't help

signal finished(of: Array, outcome: int)  # (the folders that upload held, or [the crash report's path])

static var inst: BugSend
static var crash_done := false  # this launch's crash reports were sent, or the player said no
static var _crash_went: Array = []  # this launch's crash reports that went (or that Sentry refused): never offered again
static var _offer_said := false  # (the CRASH OFFER log line: once a launch)
static var _target := {}
static var _target_read := false

var sent_n := 0  # this launch
var _queue: Array = []  # uploads waiting: each an array of folders
var _now: Array = []  # the one being sent
var _task := -1
var _http: HTTPRequest
var _wait_until := 0  # ms: the server asked us to hold off (429)


static func setup(parent: Node) -> void:
	inst = BugSend.new()
	inst.name = "BugSend"
	parent.add_child(inst)  # (under BugNote: PROCESS_MODE_ALWAYS, so a paused sortie still sends)


## Can a report be sent now?
static func available() -> bool:
	return inst != null and not target().is_empty() and inst.sent_n < MAX_SENDS


## Are saved notes put by to be sent when the game closes? In the players' build only: the Developer's own runs save to
## player-debug.txt and aren't asked.
static func collects() -> bool:
	return available() and (OS.has_feature("template") or Crash.testing or Game.automated())


## {url, key}, or {} = off.
static func target() -> Dictionary:
	if not _target_read:
		_target_read = true
		var s := DSN
		if Crash.testing or Game.automated():
			s = ""
			for a in OS.get_cmdline_user_args():
				if a.begins_with("--bugsend-dsn="):
					s = a.substr(14)
		_target = parse_dsn(s)
	return _target


## "https://<key>@<host>[/path]/<project>" -> {url: the envelope endpoint, key}. https only (http: this PC, the test).
static func parse_dsn(s: String) -> Dictionary:
	var rx := RegEx.new()
	rx.compile("^(https?)://([A-Za-z0-9]+)(?::[A-Za-z0-9]*)?@([A-Za-z0-9.\\-]+)(:\\d+)?((?:/[A-Za-z0-9._\\-]+)*)/(\\d+)/?$")
	var m := rx.search(s.strip_edges())
	if m == null:
		return {}
	if m.get_string(1) == "http" and m.get_string(3) != "127.0.0.1":
		return {}
	return {"url": "%s://%s%s%s/api/%s/envelope/" % [m.get_string(1), m.get_string(3), m.get_string(4), m.get_string(5), m.get_string(6)],
		"key": m.get_string(2)}


# ---- the outbox ----

static func box() -> String:
	return Crash.test_path("bug_outbox") if Crash.testing or Game.automated() else "user://bug_outbox"


static func _rec_path(folder: String) -> String:
	return box().path_join(folder.get_file() + ".json")


## A note saved: put by to be sent (the folder's files may still be on their way). `text` already redacted.
func hold(folder: String, text: String, state: Dictionary) -> void:
	_write(folder, {"text": text, "tags": tags(state), "callsign": str(Pilots.me.get("callsign", "")).left(60), "release": "ndiv@" + Version.number()})


## SEND REPORT pressed: the crash report at `path`. Its tags are the session's that crashed, read from the report's own
## "Name: value" lines. Pressed again (it couldn't go): the one already noted down.
func hold_crash(path: String) -> void:
	if not _record(path).is_empty():
		return
	var t := Crash.read_report(path)
	if t.length() > REPORT_HEAD + REPORT_TAIL:
		t = t.left(REPORT_HEAD) + "\n\n(... cut ...)\n\n" + t.right(REPORT_TAIL)
	t = BugNote.inst.redact(t, BugNote.inst._secret_values())
	var d := {}
	for l in t.left(3000).split("\n"):
		var k := l.get_slice(": ", 0)
		if l.contains(": ") and not d.has(k):
			d[k] = l.substr(k.length() + 2).strip_edges()
	var ver := String(d.get("Version", "?")).get_slice(" ", 0)
	var scene := String(d.get("Last scene", "")).get_file().get_basename()
	var mission := String(d.get("Mission", ""))
	var where := mission if mission != "" else (scene if scene != "" else "starting up")
	_write(path, {"report": t, "text": "Crash: " + where, "same": ["crash", ver, where], "release": "ndiv@" + ver,
		"tags": _tidy({"version": ver, "build": String(d.get("Version", "")).get_slice("build ", 1).trim_suffix(")"), "scene": scene, "mission": mission,
			"net": d.get("Network", ""), "mods": d.get("Mods", ""), "code_mod": "yes" if String(d.get("Mods", "")).contains("CODE MOD") else "", "os": d.get("OS", ""), "gpu": d.get("GPU", ""), "cpu": d.get("CPU", ""), "renderer": d.get("Renderer", ""), "stopped_in": d.get("Stopped in", ""),
			"quality": String(d.get("Graphics", "")).get_slice(" ", 0).to_lower(),  # (the preset, as F8's tag: sharp / low / custom)
			"pilot_comms": String(d.get("Graphics", "")).get_slice("PILOT COMMS ", 1).get_slice(",", 0).to_lower() if "PILOT COMMS " in String(d.get("Graphics", "")) else "",
			"render_pick": d.get("Renderer pick", "")})})  # (what override.cfg asked for and why, and a fallback: Crash.note_render_pick)


## (`of`: the bug note's folder, or the crash report's file)
func _write(of: String, rec: Dictionary) -> void:
	rec.merge({"folder": of, "id": Crypto.new().generate_random_bytes(16).hex_encode(), "at": int(Time.get_unix_time_from_system()), "launch": Crash.session_id,
		"env": "release" if OS.has_feature("template") else "dev"})
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(box()))
	var f := FileAccess.open(_rec_path(of), FileAccess.WRITE)
	if f == null:
		push_warning("BUGSEND can't write the outbox")
		return
	f.store_string(JSON.stringify(rec))
	f.close()


static func _record(folder: String) -> Dictionary:
	var p := _rec_path(folder)
	if not FileAccess.file_exists(p):
		return {}
	var j := JSON.new()
	return j.data if j.parse(FileAccess.get_file_as_string(p)) == OK and j.data is Dictionary and j.data.has("id") else {}


static func _forget(folder: String) -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_rec_path(folder)))


## Everything waiting to be sent: folders (and crash reports' paths), oldest first.
static func unsent() -> Array:
	var out: Array = []
	var g := ProjectSettings.globalize_path(box())
	if not DirAccess.dir_exists_absolute(g):
		return out
	for fn in DirAccess.get_files_at(g):
		if not fn.ends_with(".json"):
			continue
		var rec := _record(fn.get_basename())  # (the file's named after it: _rec_path)
		var folder := String(rec.get("folder", fn.get_basename()))
		var age := (Time.get_unix_time_from_system() - float(rec.get("at", 0))) / 86400.0
		if rec.is_empty() or age > KEEP_DAYS or not (rec.has("report") or DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(folder))):
			_forget(folder)  # (broken, too old, or the snapshot itself was pruned)
		else:
			out.append(folder)
	out.sort()
	return out


## The bug notes waiting (BugQuit asks about them).
static func notes() -> Array:
	return unsent().filter(func(f): return not _record(f).has("report"))


## What the main menu offers: an earlier launch's notes (this one's are asked about when the game closes), a crash report that
## couldn't go.
static func left_over() -> Array:
	return unsent().filter(func(f):
		var r := _record(f)
		return r.has("report") or String(r.get("launch", "")) != Crash.session_id)


## What the player typed in one of them.
static func text_of(folder: String) -> String:
	return String(_record(folder).get("text", "")).strip_edges()


static func forget(of: Array) -> void:
	for f in of:
		_forget(f)


# ---- sending ----

## Bug notes in one upload, crash reports on their own. Returns how many uploads: each ends in finished(of, outcome).
func send_all(of: Array) -> int:
	var crashes := of.filter(func(f): return _record(f).has("report"))
	var rest := of.filter(func(f): return not f in crashes)
	if not rest.is_empty():
		send(rest)
	for f in crashes:
		send([f])
	return crashes.size() + (0 if rest.is_empty() else 1)


## These reports as one upload, their files all there (one at a time; the rest wait their turn). Ends in finished(of, outcome).
func send(of: Array) -> void:
	if of.is_empty() or of == _now or of in _queue:
		return
	_queue.append(of.duplicate())
	_next.call_deferred()


func _next() -> void:
	if not _now.is_empty() or _queue.is_empty():
		return
	_now = _queue.pop_front()
	var recs := _now.map(func(f): return _record(f)).filter(func(r): return not r.is_empty())
	if recs.is_empty() or target().is_empty():
		_end(REFUSED)
	elif Time.get_ticks_msec() < _wait_until or sent_n >= MAX_SENDS:
		_end(LATER)
	else:
		_task = WorkerThreadPool.add_task(_make.bind(recs), false, "bug reports to send")


## (a worker) The request's body.
func _make(recs: Array) -> void:
	_post.call_deferred(envelope(together(recs), all_files(recs)).compress(FileAccess.COMPRESSION_GZIP))


func _post(body: PackedByteArray) -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)  # (done: it called us)
		_task = -1
	_http = HTTPRequest.new()
	_http.timeout = TIMEOUT
	_http.use_threads = true
	_http.max_redirects = 0
	_http.body_size_limit = 65536
	add_child(_http)
	_http.request_completed.connect(_answered)
	LogBatch.out("BUGSEND sending %s (%d KB)" % [_named(), body.size() / 1024])
	var t := target()
	var err := _http.request_raw(t["url"], PackedStringArray(["Content-Type: application/x-sentry-envelope", "Content-Encoding: gzip",
		"X-Sentry-Auth: Sentry sentry_version=7, sentry_client=%s, sentry_key=%s" % [CLIENT, t["key"]], "User-Agent: " + CLIENT]),
		HTTPClient.METHOD_POST, body)
	if err != OK:
		_answered(HTTPRequest.RESULT_CANT_CONNECT, 0, PackedStringArray(), PackedByteArray())


func _answered(result: int, code: int, headers: PackedStringArray, _body: PackedByteArray) -> void:
	_http.queue_free()
	_http = null
	LogBatch.out("BUGSEND %s: result %d, HTTP %d" % [_named(), result, code])
	if result == HTTPRequest.RESULT_SUCCESS and code == 429:
		var s := 60.0
		for h in headers:
			if h.to_lower().begins_with("retry-after:"):
				s = clampf(h.get_slice(":", 1).strip_edges().to_float(), 1.0, 3600.0)
		_wait_until = Time.get_ticks_msec() + int(s * 1000.0)
	_end(outcome_of(result, code))


func _named() -> String:
	return ", ".join(_now.map(func(f): return String(f).get_file()))


static func outcome_of(result: int, code: int) -> int:
	if result != HTTPRequest.RESULT_SUCCESS:
		return LATER  # (offline, timed out, cut off)
	if code == 200:
		return SENT
	return REFUSED if code >= 400 and code < 500 and code != 408 and code != 429 else LATER


func _end(outcome: int) -> void:
	var of := _now
	_now = []
	if outcome == SENT:
		sent_n += 1
	if outcome != LATER:
		forget(of)  # (arrived, or never will: the saved copies stay either way)
	finished.emit(of, outcome)
	_next.call_deferred()


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


# ---- what's in it ----

## Short facts to sort reports by in Sentry (its limit: 200 characters each).
static func tags(state: Dictionary) -> Dictionary:
	var ms: Dictionary = state["mission"] if state.get("mission") is Dictionary else {}
	var st: Dictionary = state["story"] if state.get("story") is Dictionary else {}
	var nt: Dictionary = state["net"] if state.get("net") is Dictionary else {}
	var t := {"version": Version.number(), "build": Version.build(), "scene": state.get("scene", ""), "mission": ms.get("id", ""), "beat": st.get("beat", ""),
		"net": nt.get("role", ""), "mods": Mods.summary(), "code_mod": "yes" if Mods.code_mod() != "" else "", "quality": Game.quality, "os": "%s %s" % [OS.get_name(), OS.get_version()],
		"gpu": RenderingServer.get_video_adapter_name(), "cpu": OS.get_processor_name(),
		"renderer": RenderingServer.get_current_rendering_driver_name()}  # (d3d12 / vulkan, or opengl3 when the card ran neither: NDIV-1Y, NDIV-Q)
	return _tidy(t)


static func _tidy(t: Dictionary) -> Dictionary:
	var out := {}
	for k in t:
		var v := str(t[k]).replace("\n", " ").strip_edges().left(190)
		if v != "":
			out[k] = v
	return out


## Several notes as one: the newest's tags and version, every note's text (numbered; a long one's whole text is in its note.txt).
static func together(recs: Array) -> Dictionary:
	var out: Dictionary = (recs.back() as Dictionary).duplicate(true)
	if recs.size() == 1:
		return out
	var each := maxi(40, MAX_TEXT / recs.size() - 60)
	var ids := ""
	var bits := PackedStringArray(["%d bug reports" % recs.size()])
	for i in recs.size():
		var r: Dictionary = recs[i]
		var tg: Dictionary = r.get("tags", {})
		var t := _fit(String(r.get("text", "")))
		ids += String(r["id"])
		bits.append("#%d  %s\n%s" % [i + 1, tg.get("mission", tg.get("scene", "")), t if t.length() <= each else t.left(each) + "..."])
	out["text"] = "\n\n".join(bits)
	out["id"] = ids.md5_text()  # (the same reports tried again: the same id, so Sentry never counts them twice)
	out["tags"]["reports"] = str(recs.size())
	return out


## Every report's files for one upload: the text ones first, then the pictures while there's room (MAX_FILES).
static func all_files(recs: Array) -> Array:
	var per := recs.map(func(r): return files_of(r))
	var out: Array = []
	var room := MAX_FILES
	for pictures in [false, true]:
		for i in per.size():
			for f: Dictionary in per[i]:
				var n: int = (f["data"] as PackedByteArray).size()
				if (f["type"] == "image/jpeg") != pictures or n > room:
					continue
				room -= n
				if recs.size() > 1:  # (Sentry shows screenshot-1.jpg to -3.jpg as pictures; the rest are in its list of files)
					f["name"] = "%s-%d.%s" % [String(f["name"]).get_basename(), i + 1, String(f["name"]).get_extension()]
				out.append(f)
	return out


## One report's files: [{name, type, data}].
static func files_of(rec: Dictionary) -> Array:
	if rec.has("report"):
		return [{"name": "crash_report.txt", "type": "text/plain", "data": String(rec["report"]).to_utf8_buffer()}]
	var folder := String(rec["folder"])
	var out: Array = []
	for fn in ["note.txt", "state.json", "log_tail.txt"]:
		var p := folder.path_join(fn)
		if FileAccess.file_exists(p):
			out.append({"name": fn, "type": "application/json" if fn.ends_with(".json") else "text/plain", "data": FileAccess.get_file_as_bytes(p)})
	var shot := folder.path_join("screenshot.png")
	if FileAccess.file_exists(shot):
		var img := Image.new()
		if img.load_png_from_buffer(FileAccess.get_file_as_bytes(shot)) == OK:
			img.convert(Image.FORMAT_RGB8)
			if img.get_width() > SHOT_W:
				img.resize(SHOT_W, maxi(1, roundi(img.get_height() * float(SHOT_W) / img.get_width())), Image.INTERPOLATE_LANCZOS)
			out.append({"name": "screenshot.jpg", "type": "image/jpeg", "data": img.save_jpg_to_buffer(SHOT_Q)})  # (Sentry shows the picture by this name)
	return out


## A Sentry envelope: its header, the feedback (or the crash, as an error), the files; each item a one-line JSON header (with the payload's length),
## the payload, a newline.
static func envelope(rec: Dictionary, files: Array) -> PackedByteArray:
	var sdk := {"name": CLIENT.get_slice("/", 0), "version": CLIENT.get_slice("/", 1)}
	var out := (JSON.stringify({"event_id": rec["id"], "sent_at": _iso(int(Time.get_unix_time_from_system())), "sdk": sdk}) + "\n").to_utf8_buffer()
	var crash := rec.has("report")
	var body := {"event_id": rec["id"], "timestamp": _iso(int(rec["at"])), "platform": "other", "level": "fatal" if crash else "info", "release": rec.get("release", ""),
		"environment": rec.get("env", ""), "tags": rec.get("tags", {}),
		"sdk": {"name": sdk["name"], "version": sdk["version"], "settings": {"infer_ip": "never"}}}  # (asks Sentry not to note the sender's IP)
	if crash:
		body["message"] = rec["text"]
		body["fingerprint"] = rec["same"]  # (one entry per version and mission, however many players)
	else:
		var feedback := {"message": _fit(String(rec.get("text", "")))}
		if String(rec.get("callsign", "")) != "":
			feedback["name"] = rec["callsign"]
		body["contexts"] = {"feedback": feedback}
	out.append_array(_item({"type": "event" if crash else "feedback", "content_type": "application/json"}, JSON.stringify(body).to_utf8_buffer()))
	for f in files:
		out.append_array(_item({"type": "attachment", "filename": f["name"], "content_type": f["type"]}, f["data"]))
	return out


static func _item(head: Dictionary, data: PackedByteArray) -> PackedByteArray:
	head["length"] = data.size()
	var out := (JSON.stringify(head) + "\n").to_utf8_buffer()
	out.append_array(data)
	out.append(10)
	return out


static func _fit(t: String) -> String:
	t = t.strip_edges()
	if t == "":
		return "(nothing typed)"
	t = t.left(MAX_TEXT)
	while t.to_utf8_buffer().size() > MAX_TEXT_BYTES:
		t = t.left(int(t.length() * 0.9))
	return t


static func _iso(unix: int) -> String:
	return Time.get_datetime_string_from_unix_time(unix) + "Z"


# ---- the main menu: the crash report ----

## Should the menu offer to send it? (Once: not again this launch after it went or the player said no; one that couldn't go
## is the Banner's.)
static func crash_to_offer() -> bool:
	return Crash.crash_report != "" and available() and not crash_done and not crash_paths().is_empty()


## What CrashOffer sends, oldest first: this start's crash report and any an earlier start wrote but never offered
## (Crash.crash_reports), less those put by to send already (the Banner's), gone this launch, or deleted.
static func crash_paths() -> Array:
	var all: Array = Crash.crash_reports.duplicate()
	if Crash.crash_report != "" and not Crash.crash_report in all:
		all.append(Crash.crash_report)
	return all.filter(func(p): return not p in _crash_went and _record(p).is_empty() and FileAccess.file_exists(p))


## The main menu, before it asks: an earlier start wrote crash reports and never offered them (it died, or was closed, before
## its menu came up), and there's no new one for CrashOffer to take them with: put them by for the unsent reports' line
## (Banner), which asks. Nothing goes unasked.
static func hold_unoffered() -> void:
	if Crash.crash_report != "" or not available():
		return
	var paths := crash_paths()
	for p in paths:
		inst.hold_crash(p)
		Crash.crash_reports.erase(p)  # (the outbox's now: sent or dropped there, never put by again)
	if not paths.is_empty():
		LogBatch.out("CRASH HELD %d earlier crash report%s never offered, for the unsent line: %s" % [paths.size(), "" if paths.size() == 1 else "s",
			", ".join(paths.map(func(p): return String(p).get_file()))])
		Crash.offered()


## Under the menu's "the last session ended unexpectedly" line (its parent: they hide together, unless the menu keeps the
## line for RESTART NOW: keep_banner). SEND REPORT, NO THANKS.
## Every report in crash_paths() in one ask: SEND REPORT sends them all, NO THANKS drops them all.
class CrashOffer extends VBoxContainer:
	## NO THANKS with keep_banner: the menu hides only this (menu.gd _offer_gone).
	signal dropped
	var keep_banner := false
	var _paths := BugSend.crash_paths()
	var _todo: Array = []  # not gone yet (TRY AGAIN sends only these)
	var _left := 0  # uploads still to come
	var _bad := 0
	var _line: Label
	var _send_b: Button
	var _no_b: Button
	var _what: Label

	func _init() -> void:
		set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		offset_top = 4
		grow_horizontal = Control.GROW_DIRECTION_BEGIN
		add_theme_constant_override("separation", 4)
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_END
		row.add_theme_constant_override("separation", 12)
		add_child(row)
		_line = BugNote._label("", 16, BugNote.AMBER)
		_line.visible = false
		row.add_child(_line)
		_send_b = BugNote._button("SEND REPORT", send)
		row.add_child(_send_b)
		_no_b = BugNote._button("NO THANKS", drop)
		row.add_child(_no_b)
		_what = BugNote._label("Sends it to the Developer through Sentry:\nthe game's log and your PC's specs.", 12, Color(BugNote.DIM, 0.85))
		_what.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		add_child(_what)
		for l in [_line, _what]:
			l.add_theme_color_override("font_shadow_color", Color.BLACK)

	func _ready() -> void:
		BugSend.inst.finished.connect(_done)
		_todo = _paths.duplicate()
		Crash.offered()  # (asked: the next start doesn't ask about these again)
		if not BugSend._offer_said:
			BugSend._offer_said = true
			LogBatch.out("CRASH OFFER %d crash report%s: %s" % [_paths.size(), "" if _paths.size() == 1 else "s", ", ".join(_paths.map(func(p): return String(p).get_file()))])

	func send() -> void:
		_send_b.visible = false
		_no_b.visible = false
		_what.visible = false
		_line.visible = true
		_line.text = "Sending..."
		_left = _todo.size()
		_bad = 0
		for p in _todo:
			BugSend.inst.hold_crash(p)
			BugSend.inst.send([p])

	func drop() -> void:
		BugSend.crash_done = true
		if keep_banner:
			dropped.emit()
		else:
			get_parent().visible = false

	func _done(of: Array, outcome: int) -> void:
		if of.size() != 1 or not of[0] in _todo:
			return
		if outcome != BugSend.LATER:
			_todo.erase(of[0])
			BugSend._crash_went.append(of[0])
		_bad += 0 if outcome == BugSend.SENT else 1
		_left -= 1
		if _left > 0:
			return
		_line.text = "Sent. Thank you!" if _bad == 0 else "Couldn't send it."
		_send_b.text = "TRY AGAIN"
		_send_b.visible = not _todo.is_empty()
		BugSend.crash_done = _todo.is_empty()


# ---- the main menu: reports that never got through ----

## "1 bug report wasn't sent."  SEND  DON'T SEND. The menu adds it only when there's something to offer.
class Banner extends HBoxContainer:
	var _line: Label
	var _btns: Array = []
	var _of := BugSend.left_over()
	var _left := 0  # uploads still to come
	var _bad := 0

	func _init() -> void:
		set_anchors_preset(Control.PRESET_TOP_RIGHT)  # (clear of the FPS counter, the crash line and the error count)
		grow_horizontal = Control.GROW_DIRECTION_BEGIN
		offset_left = -70
		offset_right = -70
		add_theme_constant_override("separation", 12)
		_line = Label.new()
		_line.add_theme_font_override("font", Game.font)
		_line.add_theme_font_size_override("font_size", 16)
		_line.add_theme_color_override("font_color", BugNote.AMBER)
		_line.add_theme_color_override("font_shadow_color", Color.BLACK)
		add_child(_line)
		for b in [["SEND", send], ["DON'T SEND", drop]]:
			var btn := BugNote._button(b[0], b[1])
			_btns.append(btn)
			add_child(btn)
		_line.text = "1 bug report wasn't sent." if _of.size() == 1 else "%d bug reports weren't sent." % _of.size()

	func send() -> void:
		for b in _btns:
			b.visible = false
		_line.text = "Sending..."
		BugSend.inst.finished.connect(_one)
		_left = BugSend.inst.send_all(_of)

	func drop() -> void:
		BugSend.forget(_of)
		BugSend._crash_went.append_array(_of)  # (a crash report among them: not CrashOffer's again this launch)
		visible = false

	func _one(of: Array, outcome: int) -> void:
		if not of.any(func(f): return f in _of):
			return
		if outcome != BugSend.LATER:
			BugSend._crash_went.append_array(of)
		_left -= 1
		_bad += 0 if outcome == BugSend.SENT else 1
		if _left <= 0:
			BugSend.inst.finished.disconnect(_one)
			_line.text = "Sent. Thank you!" if _bad == 0 else "Couldn't send. It'll ask again next time."
