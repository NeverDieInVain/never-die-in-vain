class_name RenderFallback
extends RefCounted
## AFTER A CRASH ON DIRECTX 12, VULKAN FROM THE NEXT START (the Developer 2026-12-17: "build it", for 0.7.8).
##
## 0.7.7's crash reports (Sentry NDIV-1N/1T/1V/1W, a player's log on an Intel Arc A770) died at startup, at the load's
## "cockpit and weapons" step (the first 3D draw) or froze on the first frames, several with DirectX 12's "device
## removed" (0x887a0005) in the Godot log. So when the last session's renderer failed while it ran on DIRECTX 12
## (RenderApi; 0.7.8: any unclean end, see below), the game switches itself to VULKAN, written to the override file at
## once (RenderApi.choose: the engine reads it at startup, so from the next start).
##
## Never on an AMD card (the Developer: "what about if they are AMD, would that be prevented automatically"): DIRECTX
## 12 is the default because AMD's Vulkan driver crashed every mission load on RX 9070 cards (amdvlk64.dll,
## tester-load-crash notes), so an AMD player is left on DIRECTX 12. Nor when the player picked DIRECTX 12 in SETTINGS
## themselves (the key in the override file; RESET TO DEFAULTS clears it), nor for a session that died closing the
## game (the engine's known crashes at exit, not the renderer). That makes it once: after the switch the game runs on
## VULKAN, and a player who puts DIRECTX 12 back has picked it. (0.7.9: and back once, below.)
##
## ONLY AFTER A RENDERER FAILURE (0.7.9, the Developer 2026-12-19: "Yes, change it"). 0.7.8 switched after any unclean end
## on DIRECTX 12: the game killed from Task Manager, a close that left the lock, the PC losing power. Now the end has to look
## like the renderer died (Crash._check_previous hands over what it found): Windows' crash record has a crash (in any file),
## the session froze (the freeze watch's "Froze: yes"), or its log says the graphics card dropped out (card_lost: the crash
## report's own GPU_LOST, and the names DirectX and Vulkan give it). Frames still running, no record and nothing in the
## log: no switch.
##
## AND BACK, ONCE. A session started on VULKAN by that switch that fails the same way goes back to DIRECTX 12 from the next
## start, and the record (user://render_fallback.cfg) says both have failed on this PC: from then on the game never switches
## by itself again, either way. DIRECTX 12 is the one kept, as the safest: it's the game's default, so a fresh unzip (no
## override.cfg) or RESET TO DEFAULTS lands there too and nothing flips under the player; it's what most players run; and
## it never loads AMD's Vulkan driver. Past that, the player's RENDERER in SETTINGS decides.
##
## A RENDERER THE PLAYER PICKED is never changed, either way: the override file keeps why its RENDERER is what it is
## (RenderApi.choose), so only the game's own switch is ever switched back. A VULKAN there with no reason kept (0.7.8 kept
## none, its own switch's included) is left alone too: it may be the player's. (0.7.8's switch only ever wrote VULKAN, so a
## DIRECTX 12 with no reason was picked in SETTINGS.)
##
## BUT FOR AMD'S VULKAN DRIVER (0.7.11, the Developer 2026-12-22, asked: "up to you"; NDIV-46, an RX 7900 XT on a VULKAN its
## player had picked, two crashes): Windows' crash record naming amdvlk64.dll puts even a picked VULKAN back to DIRECTX 12,
## which never loads that driver. Once: the record keeps it ("amd_vulkan"), and a VULKAN picked again after that stands.
##
## Crash._check_previous calls it for each session that ended uncleanly. A test run (any user argument) writes its
## own copy of the override file, never the real one (RenderThread.file_path). tools/render_fallback_check.gd fakes the
## previous sessions for every case.
##
## A switch that couldn't be written (the game's folder not writable: the save's error) is no switch: the main menu says
## nothing, and the record below says so (0.7.9; 0.7.8 told the player VULKAN was coming all the same). Nor is VULKAN
## asked for again when the override file already asks for it and the engine ran DIRECTX 12: Godot's own fallback, the
## card or its driver didn't start VULKAN.
##
## THE RENDERER PICK (0.7.9, player reports NDIV-2B / NDIV-28: an Intel Iris Xe froze on DIRECTX 12 in 0.7.8, and two
## hours after the start that should have switched it, froze on DIRECTX 12 again; nothing could say whether the switch
## was never made, was undone, or the engine fell back). note_start, at every start after Crash._check_previous, puts
## one line in the crash lock (Crash.note_render_pick: "Renderer pick:" in the crash and F8 reports, Sentry's render_pick
## tag) and the log: what the engine was asked for and what it runs, flagged when they differ; the override file as this
## start found it, with why (RenderApi keeps the reason beside the pick: after a crash, picked in SETTINGS, RESET TO
## DEFAULTS; none = written by 0.7.8 or before, or by something else) and any settings in it that aren't the game's;
## what this start found at the last session's end and did about it (every start, 0.7.9: "nothing unclean" too); the last
## automatic switch, and whether both renderers have failed (kept in user://, so one that was never written, or a file
## deleted or replaced since, still shows).

## "d3d12" when this start switched from DIRECTX 12 to VULKAN, "vulkan" when it switched back to DIRECTX 12, else "" (for
## the main menu's line).
static var switched_from := ""
## This start's switch back was for AMD's Vulkan driver (the main menu's line says so).
static var amd_back := false
## The override file the engine read, as this start found it (before after_crash writes it): _read_file's.
static var _start := {}
## What this start found at each session that ended uncleanly, and did about it, for the record ("" = none ended so).
static var _this_start := ""
## RENDER THREAD's and RENDERER's own keys in the override file (any other is someone else's).
const OURS := ["rendering/driver/threads/thread_model", "rendering/driver/threads/thread_model.template",
	"rendering/rendering_device/driver.windows", "rendering/rendering_device/driver.template"]
## Besides Crash.GPU_LOST, what a log says when the graphics card dropped out (lower case): DirectX's and Vulkan's names
## for it. The game never prints these itself (the decision says "the graphics card dropped out"), and card_lost skips its
## own RENDERER PICK lines all the same, so a report never finds them in what the game wrote about the session before.
const CARD_LOST := ["device removed", "dxgi_error_device_", "vk_error_device_lost"]
## How the override file's reason starts when the game switched it (RenderApi.choose): how a later start tells the game's
## own switch from the player's pick. ("switched after session": f74300077's words, never released.)
## DirectX 12 failing to make its picture's buffers again, over and over: the card is gone though nothing says so (0.7.11's reports,
## Sentry 2026-12-24). A few in a row can be a window being resized or minimised; SWAP_N of them aren't.
const SWAP_FAILED := "renderingdevicedriverd3d12::swap_chain_resize"
const SWAP_N := 30
const WHY_TO_VULKAN := "switched to VULKAN after session"
const WHY_BACK := "switched back to DIRECTX 12 after session"
const WHY_AMD := "back to DIRECTX 12, AMD's Vulkan driver crashed: session"
## AMD's Vulkan driver, as Windows' crash record names the file that crashed (lower case).
const AMD_VULKAN := "amdvlk"

## 0.7.8'S OWN SWITCH, RECOGNISED (0.7.9). 0.7.8 kept no reason in override.cfg, for its switch or for a pick in SETTINGS, so
## a VULKAN it switched to was left alone like a pick, and never switched back (crash triage 2026-12-19: an RTX 4060 laptop
## 0.7.8 moved to VULKAN after a freeze on DIRECTX 12 froze on VULKAN too). Its switch logged two lines, one after the other,
## in that session's Godot log (user://logs, the last 10 starts) and session log (in its crash report, user://crash, if that
## session too ended uncleanly):
##   RENDERER VULKAN chosen (from the next start): <the override file>
##   RENDERER FALLBACK session <the one that ended> ended uncleanly on DIRECTX 12 (<the card>): VULKAN from the next start
## A pick in SETTINGS logged the first alone. So a VULKAN with no reason is 0.7.8's switch only when all of these hold
## (match_078), and is left alone otherwise:
##   - a log or crash report holds the two lines together, the first naming this override file (not another copy's), saved;
##   - the session that wrote them is 0.7.8's (its "SESSION" / "Version:" line), and nothing in its log after them picks a
##     RENDERER again;
##   - the override file was last written within SWITCH_WINDOW s after that session started (its id's time): nothing wrote
##     it after the switch (a pick in SETTINGS, RENDER THREAD, AUTO-CONFIGURE, RESET TO DEFAULTS all would move it).
## Once recognised, its reason is written into the file (WHY_TO_VULKAN ... "0.7.8's switch"), so no later start looks again.
const SWITCH_WINDOW := 120
## The engine stopping itself: Windows' "fast fail" in the game's own .exe, not in a driver. 0.7.12's PILOT COMMS crash was one
## (nine players' PCs, 2026-12-26), and each was switched off a renderer with nothing wrong with it, then told both had failed. A whole number divided by zero
## there is a script's mistake (NDIV-A4: a code mod's missing file).
static func engine_stop(record: String) -> bool:
	var file := record.get_slice(" in ", 1).get_slice(" ", 0).to_lower()
	var rec := record.to_lower()
	return (rec.begins_with("0xc0000409") or rec.begins_with("0xc0000094")) and file.ends_with(".exe") and (file.begins_with("ndiv") or file.begins_with("godot"))


## Where match_078 looks ([] = the crash reports' folder and Godot's logs; a test: its own fakes).
static var evidence_dirs: Array = []
## This start's look at a VULKAN with no reason: what it found, for the RENDERER PICK line ("" = no such file).
static var _note_078 := ""
## The reason, when recognised but couldn't be written (the folder not writable): this start uses it all the same.
static var _why_078 := ""


## Crash._check_previous: one session that ended uncleanly (its lock's fields: "session", "renderer", "doing", ...) and what
## its end looked like: {"froze": how ("" = no freeze), "record": Windows' crash record ("" = none), "card_lost": its log
## says the graphics card dropped out, "watch": the freeze watch was on}.
static func after_crash(info: Dictionary, end: Dictionary) -> void:
	_at_start()
	var sid := String(info.get("session", "?"))
	var prev := _ran(info)
	var did := "nothing more (this start has switched already)"
	if switched_from == "":
		var gpu := "%s / %s" % [RenderingServer.get_video_adapter_vendor(), RenderingServer.get_video_adapter_name()]
		var file := _file_now()
		var e := end.duplicate()
		e["doing"] = String(info.get("doing", ""))
		e["amd_before"] = _state("amd_vulkan") != ""
		did = _act(decide(e, prev, _running(), gpu, file, _state("both_failed")), sid, end_text(end), file)
	_this_start += "%ssession %s on %s ended: %s. Done: %s" % ["; " if _this_start != "" else "", sid, _name(prev), end_text(end), did]


## What to do after a session that ended uncleanly, from plain values (a test can try every case): [to, why]. to = "vulkan"
## (switch to VULKAN), "d3d12" (switch back to DIRECTX 12) or "" (nothing, and why says why). end: after_crash's, with the
## lock's "doing" and "amd_before" (AMD's Vulkan driver has had its one switch back); prev: the renderer that session ran; now: this start's; file: _file_now's; both: the record that both
## renderers have failed ("" = not).
static func decide(end: Dictionary, prev: String, now: String, gpu: String, file: Dictionary, both: String) -> Array:
	if OS.get_name() != "Windows":
		return ["", "Linux: Vulkan only, no renderer switching"]
	if String(end.get("froze", "")) == "" and String(end.get("record", "")) == "" and not end.get("card_lost", false):
		return ["", "not a renderer failure"]
	if String(end.get("doing", "")).contains("closing the game"):
		return ["", "it died closing the game (the engine at exit, not the renderer)"]
	if String(end.get("froze", "")) == "" and not end.get("card_lost", false) and engine_stop(String(end["record"])):
		return ["", "the engine stopped itself (%s in the game's own file), not the renderer" % String(end["record"]).left(10)]
	if not prev in ["d3d12", "vulkan"]:
		return ["", "it ran on %s" % _name(prev)]
	var id := String(file.get("id", ""))
	var by := String(file.get("by", ""))
	if prev == "vulkan" and id == "vulkan" and by in ["hand", "unknown"] and not end.get("amd_before", false) and String(end.get("record", "")).to_lower().contains(AMD_VULKAN):
		return ["d3d12", "AMD's Vulkan driver crashed", "amd"]
	if by == "amd":
		return ["", "AMD's Vulkan driver crashed before, so it stays on DIRECTX 12, and SETTINGS > RENDERER decides"]
	if by == "hand":
		return ["", "the player picked %s in SETTINGS" % _name(id)]
	if by == "unknown":
		return ["", "%s in override.cfg has no reason the game wrote (0.7.8 or before, or something else): maybe the player's own pick, so left alone" % _name(id)]
	if both != "" or by == "back":
		return ["", "DIRECTX 12 and VULKAN have both failed on this PC already, so no more switching: it stays on %s, and SETTINGS > RENDERER decides" % _name(id if id != "" else "d3d12")]
	if prev == "d3d12":
		if is_amd(gpu):
			return ["", "an AMD card (AMD's Vulkan driver crashed mission loads)"]
		if id == "vulkan":  # (the game's switch, made at the start before that session)
			if now == "d3d12":
				return ["", "VULKAN is already asked for, and the engine fell back to DIRECTX 12 (VULKAN didn't start on this card or driver)"]
			return ["", "VULKAN is already asked for, from this start"]
		return ["vulkan", "DIRECTX 12 failed"]
	if id == "vulkan" and by == "auto":
		return ["d3d12", "VULKAN, the game's switch, failed too"]
	if id == "d3d12":
		return ["", "DIRECTX 12 is already asked for"]
	return ["", "VULKAN wasn't the game's switch (no RENDERER in override.cfg: the engine's own choice)"]


## Carries out decide's answer. What was done, for the record.
static func _act(d: Array, sid: String, looked: String, file: Dictionary) -> String:
	var to := String(d[0])
	if to == "":
		return "nothing, " + String(d[1])
	var from := "d3d12" if to == "vulkan" else "vulkan"
	var amd := d.size() > 2 and String(d[2]) == "amd"
	var reason := "%s %s failed on %s (%s)" % [WHY_TO_VULKAN if to == "vulkan" else (WHY_AMD if amd else WHY_BACK), sid, _name(from), looked]
	var err := RenderApi.choose(to, reason)
	if err != OK:
		return "%s NOT WRITTEN (%s: the game's folder can't be written?), so %s again" % [_name(to), error_string(err), _name(from)]
	switched_from = from
	amd_back = amd
	var when := Time.get_datetime_string_from_system(false, true)
	_save("last", "%s, %s" % [when, reason])
	if amd:
		_save("amd_vulkan", "%s: session %s (%s)" % [when, sid, looked])
	elif to == "d3d12":
		_save("both_failed", "%s: VULKAN failed in session %s (%s), after the switch from DIRECTX 12 (%s)" % [when, sid, looked, String(file.get("why", ""))])
	return "%s written, from the next start (%s)" % [_name(to), d[1]]


## What a session's end looked like, in words (never the log's own words for a lost card: see CARD_LOST).
static func end_text(end: Dictionary) -> String:
	var s := PackedStringArray()
	if String(end.get("froze", "")) != "":
		s.append(String(end["froze"]))
	if String(end.get("record", "")) != "":
		s.append("Windows' crash record " + String(end["record"]))
	if end.get("card_lost", false):
		s.append("its log says the graphics card dropped out")
	if s.is_empty():
		return "no sign of the renderer dying (%s, no Windows crash record, nothing in the log of the graphics card dropping out: a kill, a power cut or a close that left the lock)" \
				% ("frames still running at the end" if end.get("watch", false) else "no freeze watch")
	return ", ".join(s)


## A crash report's text (its errors and logs) says the graphics card dropped out: Crash.GPU_LOST or CARD_LOST, in any case.
static func card_lost(text: String) -> bool:
	var marks: Array = CARD_LOST.duplicate()
	for m in Crash.GPU_LOST:
		marks.append(String(m).to_lower())
	var swaps := 0
	for line in text.to_lower().split("\n"):
		if line.contains("renderer pick"):
			continue  # (the game's own record of the session before: never evidence)
		if line.contains(SWAP_FAILED):
			swaps += 1
			if swaps >= SWAP_N:
				return true
		for m in marks:
			if line.contains(m):
				return true
	return false


## The renderer a session ran, from its lock ("forward_plus (d3d12), API 12.0"); a half-written lock: this start's.
static func _ran(info: Dictionary) -> String:
	var r := String(info.get("renderer", ""))
	var d := r.get_slice("(", 1).get_slice(")", 0) if r.contains("(") else ""
	return d if d in ["d3d12", "vulkan", "opengl3"] else _running()


static func is_amd(gpu: String) -> bool:
	var g := gpu.to_lower()
	for w in ["amd", "radeon", "ati technologies", "advanced micro devices"]:
		if g.contains(w):
			return true
	return false


## The renderer the override file asks for (the one the game writes; a test run's own copy) and who put it there: {"id"
## ("" = none: project.godot's default), "why", "by": "auto" (the switch to VULKAN), "back" (the switch back), "amd" (back, for AMD's Vulkan driver), "hand" (picked
## in SETTINGS, or a DIRECTX 12 with no reason: 0.7.8's switch only wrote VULKAN), "unknown" (a VULKAN with no reason, or a
## RENDERER the game didn't write) or "" (none)}.
static func _file_now() -> Dictionary:
	var r := _read_file(RenderThread.file_path())
	var id := String(r.get("id", ""))
	var why := String(r.get("why", ""))
	if id == "vulkan" and why == "" and _why_078 != "":  # (0.7.8's switch, recognised at this start but not written)
		r["set"] = id
		why = _why_078
	var by := ""
	if id == "":
		by = ""
	elif why == "" or String(r.get("set", "")) != id:
		by = "hand" if id == "d3d12" else "unknown"
	elif why.begins_with(WHY_TO_VULKAN) or why.begins_with("switched after session"):
		by = "auto"
	elif why.begins_with(WHY_BACK):
		by = "back"
	elif why.begins_with(WHY_AMD):
		by = "amd"
	elif why.begins_with("picked in SETTINGS"):
		by = "hand"
	else:
		by = "unknown"
	return {"id": id, "why": why, "by": by}


## Once a start (_at_start): the override file asks for VULKAN with no reason kept. Was it 0.7.8's switch? (See
## SWITCH_WINDOW.) Recognised: its reason written into the file. What was found, for the RENDERER PICK line.
static func adopt_078() -> String:
	var path := RenderThread.file_path()
	var f := _read_file(path)
	if String(f.get("id", "")) != "vulkan" or String(f.get("why", "")) != "" or String(f.get("set", "")) != "":
		return ""
	var written := FileAccess.get_modified_time(path)
	var dirs: Array = evidence_dirs if not evidence_dirs.is_empty() else [Crash.dir, "user://logs"]
	for d in dirs:
		if not DirAccess.dir_exists_absolute(d):
			continue
		for fn in DirAccess.get_files_at(d):
			if not (fn.ends_with(".log") or (fn.begins_with("report_") and fn.ends_with(".txt"))):
				continue
			var p := String(d).path_join(fn)
			if FileAccess.get_modified_time(p) + 60 < written:
				continue  # (done with before the file was last written: not the session that wrote it)
			var fa := FileAccess.open(p, FileAccess.READ)
			if fa == null or (fn.begins_with("report_") and fa.get_length() > 4194304):
				continue
			# (a Godot log: its start, where the switch is; a crash report: all of it, its logs are at the end)
			var m := match_078(fa.get_buffer(fa.get_length() if fn.begins_with("report_") else mini(fa.get_length(), 262144)).get_string_from_utf8(), path, written)
			if m.is_empty():
				continue
			var why := "%s %s ended uncleanly on DIRECTX 12 (0.7.8's switch, at the start of session %s: recognised from %s)" % [WHY_TO_VULKAN, m["prev"], m["session"], fn]
			var cf := ConfigFile.new()
			var err := cf.load(path)
			if err == OK:
				cf.set_value(RenderApi.WHY_SECTION, "renderer_set", "vulkan")
				cf.set_value(RenderApi.WHY_SECTION, "renderer_why", "%s, %s" % [why, Time.get_datetime_string_from_system(false, true)])
				err = cf.save(path)
			if err != OK:
				_why_078 = why
			return "VULKAN with no reason kept is 0.7.8's switch (%s): %s" % [fn, "its reason written" if err == OK else "its reason NOT WRITTEN (%s), used for this start" % error_string(err)]
	return "VULKAN with no reason kept, and no log or crash report shows 0.7.8's switch wrote it last: left alone (maybe the player's pick)"


## 0.7.8's switch in a log's or a crash report's text, as the evidence that it last wrote the override file at `path`,
## last written at `written` (unix time): {"session": the session whose start switched, "prev": the one that ended} or {}.
## Plain values: a test tries every case.
static func match_078(text: String, path: String, written: int) -> Dictionary:
	var rx := RegEx.create_from_string("(?m)^RENDERER VULKAN chosen \\(from the next start\\): ([^\\r\\n]*)\\r?\\nRENDERER FALLBACK session (\\S+) ended uncleanly on DIRECTX 12 \\([^\\r\\n]*\\): VULKAN from the next start\\r?$")
	var rs := RegEx.create_from_string("(?m)^SESSION (\\d{8})_(\\d{6})_\\d+\\s+0\\.7\\.8\\b")
	var rh := RegEx.create_from_string("(?m)^Session: (\\d{8})_(\\d{6})_\\d+")
	for m in rx.search_all(text):
		if m.get_string(1).strip_edges().replace("\\", "/").to_lower() != path.replace("\\", "/").to_lower():
			continue  # (another copy's override file, or NOT SAVED)
		var rest := text.substr(m.get_end())
		var section := rest.get_slice("\n--- ", 0)  # (a crash report: up to its next log)
		if section.contains("RENDERER VULKAN chosen") or section.contains("RENDERER D3D12 chosen"):
			continue  # (a RENDERER picked again after it)
		var s := rs.search(text, m.get_end())  # (that session's own line, after the switch)
		if s == null and RegEx.create_from_string("(?m)^Version: 0\\.7\\.8\\b").search(text) != null:
			s = rh.search(text)  # (a crash report about it: its header)
		if s == null:
			continue
		var started := _stamp_unix(s.get_string(1), s.get_string(2))
		if written < started - 2 or written > started + SWITCH_WINDOW:
			continue  # (the file was written at another time: not this switch's write, or written again since)
		return {"session": "%s_%s" % [s.get_string(1), s.get_string(2)], "prev": m.get_string(2)}
	return {}


## A session id's time (Crash._stamp: "20261218" "140203", the PC's local time) as unix time.
static func _stamp_unix(day: String, time: String) -> int:
	var u := Time.get_unix_time_from_datetime_dict({"year": int(day.substr(0, 4)), "month": int(day.substr(4, 2)), "day": int(day.substr(6, 2)),
		"hour": int(time.substr(0, 2)), "minute": int(time.substr(2, 2)), "second": int(time.substr(4, 2))})
	return u - int(Time.get_time_zone_from_system().get("bias", 0)) * 60


## Every start, after Crash._check_previous (crash.gd): the renderer pick's line to the log and the crash lock.
static func note_start() -> void:
	_at_start()
	var text := pick_text(_asked(), _running(), _start, _this_start, _state("last") if switched_from == "" else "", _state("both_failed"), _note_078)
	LogBatch.out("RENDERER PICK " + text)
	if Crash.has_method("note_render_pick"):  # (master's crash.gd, for 0.7.9: until it's merged into this branch)
		Crash.call("note_render_pick", text)


## The line, from plain values (a test can try every case): asked = [driver, where from ("" = the project settings with the
## override file's keys)], running = the driver ("headless", "opengl3"), start = _read_file's, this_start = after_crash's,
## last = the last automatic switch (user://, "" when this start made one), both = the record that both renderers failed,
## note_078 = adopt_078's.
static func pick_text(asked: Array, running: String, start: Dictionary, this_start: String, last: String, both := "", note_078 := "") -> String:
	var a := String(asked[0])
	var s := "%s asked%s, %s running" % [_name(a), (" (%s)" % asked[1]) if String(asked[1]) != "" else "", _name(running)]
	if running == "opengl3":
		s += ": asked for %s, running OPENGL (the card started neither: Godot's last fallback)" % _name(a)
	elif running != "headless" and running != a:
		s += ": asked for %s, running %s (the engine fell back: %s didn't start on this card or driver)" % [_name(a), _name(running), _name(a)]
	s += ". override.cfg at this start: "
	if not start.get("file", false):
		s += "none (so the game's default)"
	elif int(start.get("err", OK)) != OK:
		s += "there but unreadable (%s)" % error_string(int(start["err"]))
	else:
		var id := String(start.get("id", ""))
		s += _name(id) if id != "" else "no RENDERER in it (so the game's default)"
		if String(start.get("other", "")) != "":
			s += " (its .windows key says %s)" % _name(String(start["other"]))
		var why := String(start.get("why", ""))
		if why != "" and String(start.get("set", "")) == id:
			s += ", " + why
		elif why != "":
			s += ", NOT as the game left it (it wrote %s: %s)" % [_name(String(start.get("set", ""))) if String(start.get("set", "")) != "" else "no RENDERER", why]
		elif id != "":
			s += ", no reason kept (written by 0.7.8 or before, or by something else)"
		var others: Array = start.get("others", [])
		if not others.is_empty():
			s += "; %d setting(s) in it not the game's: %s" % [others.size(), ", ".join(PackedStringArray(others.slice(0, 4)))]
	if note_078 != "":
		s += ". " + note_078
	s += ". Last end: " + (this_start if this_start != "" else "nothing unclean (no lock left), so nothing to do")
	if last != "":
		s += ". Last automatic switch: " + last
	if both != "":
		s += ". Both renderers have failed: " + both + "; no more automatic switches"
	return s


## The override file's RENDERER, why it's that, and any setting in it that isn't the game's ({"file": false}: no file).
static func _read_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"file": false}
	var cf := ConfigFile.new()
	var err := cf.load(path)
	var r := {"file": true, "err": err}
	if err != OK:
		return r
	var t := String(cf.get_value("rendering", RenderApi.KEY + ".template", ""))
	var w := String(cf.get_value("rendering", RenderApi.KEY + ".windows", ""))
	r["id"] = t if t != "" else w
	r["other"] = w if t != "" and w != "" and w != t else ""
	r["set"] = String(cf.get_value(RenderApi.WHY_SECTION, "renderer_set", ""))
	r["why"] = String(cf.get_value(RenderApi.WHY_SECTION, "renderer_why", ""))
	var others: Array = []
	for sec in cf.get_sections():
		if sec == RenderApi.WHY_SECTION:
			continue
		for k in cf.get_section_keys(sec):
			if not "%s/%s" % [sec, k] in OURS:
				others.append("%s/%s" % [sec, k])
	r["others"] = others
	return r


## The override file the engine read at this start (beside the game; a test run's too: only read), before anything writes it.
static func _at_start() -> void:
	if _start.is_empty():
		_start = _read_file(RenderThread.override_path())
		_note_078 = adopt_078()  # (once a start: a VULKAN with no reason, 0.7.8's switch or not)


## What the engine was asked for: the command line's --rendering-driver, else the project settings with the override
## file's keys in them, as the engine read them at startup.
static func _asked() -> Array:
	var args := OS.get_cmdline_args()
	var i := args.find("--rendering-driver")
	if i >= 0 and i + 1 < args.size():
		return [args[i + 1], "the command line"]
	return [String(ProjectSettings.get_setting_with_override("rendering/rendering_device/driver")), ""]


static func _running() -> String:
	if DisplayServer.get_name() == "headless":
		return "headless"
	if RenderApi.on_opengl():
		return "opengl3"
	return RenderingServer.get_current_rendering_driver_name()


static func _name(id: String) -> String:
	match id:
		"d3d12":
			return "DIRECTX 12"
		"vulkan":
			return "VULKAN"
		"opengl3":
			return "OPENGL"
		"headless":
			return "nothing (headless)"
	return id.to_upper() if id != "" else "?"


## The record of the automatic switches, kept where the game can always write (a test run: its own copy): [fallback] "last",
## the last one (either way), and "both_failed", once VULKAN failed after the switch from DIRECTX 12 ("" = not).
static func _state_path() -> String:
	return "user://render_fallback.cfg" if RenderThread.file_path() == RenderThread.override_path() else Crash.test_path("render_fallback.cfg")


static func _state(key: String) -> String:
	var cf := ConfigFile.new()
	cf.load(_state_path())
	return String(cf.get_value("fallback", key, ""))


static func _save(key: String, line: String) -> void:
	var cf := ConfigFile.new()
	cf.load(_state_path())  # (the other key kept)
	cf.set_value("fallback", key, line)
	cf.save(_state_path())
