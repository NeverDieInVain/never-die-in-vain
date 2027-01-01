extends SceneTree
## Headless check of RenderFallback (0.7.9): the automatic DIRECTX 12 -> VULKAN switch only after a renderer failure, back
## to DIRECTX 12 once when the game's own VULKAN fails too, never again after that, and a RENDERER picked in SETTINGS never
## changed. Fakes each previous session (its lock, with a .frozen file or a log as the case needs) in a folder of its own,
## runs Crash._check_previous on it as a start would, and prints what was found and done. This run's own copy of the
## override file (never the real one) is carried from case to case, as on a player's PC.
## Windows' crash record: a real one this PC holds (Application Error, the newest), whose process id and time the fake
## lock takes. None there: that case says SKIP and only the plain decision is tried.
## 0.7.8's own switch (it kept no reason in override.cfg): fake 0.7.8 Godot logs and crash reports in a folder of their own
## (RenderFallback.evidence_dirs), timed against this run's override file.
##   Godot --headless --audio-driver Dummy --path . --script tools/render_fallback_check.gd -- --render-fallback-check
## Prints RF lines and RENDER FALLBACK CHECK: PASS / FAIL last.

const DIR := "user://crash_test/fallback_check"
const DIR_078 := "user://crash_test/fallback_check_078"  # (the fake 0.7.8 logs and reports)
var _crash: Node
## (loaded once the autoloads are up: a -s script is compiled before them, and these name Crash)
var RF: GDScript
var RA: GDScript
var RT: GDScript
var _fails := 0
var _n := 0


func _initialize() -> void:
	await process_frame
	_crash = root.get_node("Crash")
	RF = load("res://scripts/render_fallback.gd")
	RA = load("res://scripts/render_api.gd")
	RT = load("res://scripts/render_thread.gd")
	var keep_dir: String = _crash.dir
	_crash.dir = DIR
	for d in [DIR, DIR_078]:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(d))
		for f in DirAccess.get_files_at(d):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(d.path_join(f)))
	RF.evidence_dirs = [DIR_078]  # (never the real logs and reports)
	_run()
	_crash.dir = keep_dir
	print("RENDER FALLBACK CHECK: %s (%d fail(s))" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)


func _run() -> void:
	var dx := "forward_plus (d3d12), API 12.0"
	var vk := "forward_plus (vulkan), API 1.4.303"
	_reset()
	_case("a kill, no crash record (DIRECTX 12)", dx, "", "", "")
	_case("a freeze (DIRECTX 12)", dx, "14:02:03\n37\n", "", "d3d12")
	_reset()
	var rec := _real_record()
	if rec.is_empty():
		print("RF SKIP a crash record: this PC's Application log has no Application Error to borrow")
		_plain("a crash record (DIRECTX 12), plain values", {"record": "0xC0000005 (access violation) in nvwgf2umx.dll"}, "d3d12", {}, "", "vulkan")
	else:
		_case("a crash record (DIRECTX 12), Windows' own for pid %d" % rec["pid"], dx, "", "", "d3d12", rec)
	_reset()
	_case("device removed in the log (DIRECTX 12)", dx, "", "ERROR: Presenting swapchain failed with error 0x887a0005.\n", "d3d12")
	_reset()
	var swap := "   at: RenderingDeviceDriverD3D12::swap_chain_resize (drivers/d3d12/rendering_device_driver_d3d12.cpp:2620)\n"
	_case("the swap chain failed a few times, then a kill (DIRECTX 12)", dx, "", swap.repeat(5), "")
	_reset()
	_case("the swap chain failed over and over (DIRECTX 12)", dx, "", swap.repeat(40), "d3d12")
	# (the override file now asks for VULKAN, the game's switch: the next sessions run it)
	_case("after the switch, the game's VULKAN froze", vk, "20:11:40\n12\n", "", "vulkan")
	_case("after the switch back, VULKAN froze again (the switch back applies from the next start)", vk, "20:30:02\n9\n", "", "")
	_case("after the switch back, DIRECTX 12 lost the card", dx, "", "ERROR: DXGI_ERROR_DEVICE_HUNG\n", "")
	_case("after both failed, a kill on DIRECTX 12", dx, "", "", "")
	RF.note_start()  # (the RENDERER PICK line for that start)
	RF.switched_from = ""
	RF._this_start = ""
	RF.note_start()  # (and for a start with no lock left)
	_reset()
	RA.choose("d3d12")  # (picked in SETTINGS)
	_case("DIRECTX 12 picked in SETTINGS, froze", dx, "09:00:00\n30\n", "", "")
	RA.choose("vulkan")
	_case("VULKAN picked in SETTINGS, froze", vk, "09:10:00\n30\n", "", "")
	_case("VULKAN picked in SETTINGS, the card lost", vk, "", "ERROR: VK_ERROR_DEVICE_LOST\n", "")
	_reset()
	var cf := ConfigFile.new()  # (0.7.8's file: the keys, no reason; its switch or the player's pick)
	cf.set_value("rendering", RA.KEY + ".windows", "vulkan")
	cf.set_value("rendering", RA.KEY + ".template", "vulkan")
	cf.save(RT.file_path())
	_case("VULKAN from 0.7.8 (no reason kept), no log or report of it, froze", vk, "11:00:00\n20\n", "", "")
	# 0.7.8's switch: its two lines, in that session's Godot log or its crash report, and override.cfg written at its start.
	_v078("log", _sw(RT.file_path()), -5)
	_case("0.7.8's switch (its Godot log) recognised, then VULKAN froze", vk, "12:00:00\n15\n", "", "vulkan", {}, "0.7.8's switch")
	_v078("report", _sw(RT.file_path()), -8)
	_case("0.7.8's switch (its crash report) recognised, then VULKAN froze", vk, "12:10:00\n15\n", "", "vulkan", {}, "0.7.8's switch")
	_v078("log", "RENDERER VULKAN chosen (from the next start): %s\n" % RT.file_path(), -40)
	_case("VULKAN picked in SETTINGS under 0.7.8 (no switch line), froze", vk, "12:20:00\n15\n", "", "", {}, "left alone")
	_v078("log", _sw(RT.file_path()), -3 * 86400)
	_case("0.7.8's switch line 3 days older than override.cfg's last write, froze", vk, "12:30:00\n15\n", "", "", {}, "left alone")
	_v078("log", _sw("C:/Games/NDIV 0.7.8/override.cfg"), -5)
	_case("0.7.8's switch line for another copy's override.cfg, froze", vk, "12:40:00\n15\n", "", "", {}, "left alone")
	_v078("log", _sw(RT.file_path()) + "RENDERER D3D12 chosen (from the next start): %s\nRENDERER VULKAN chosen (from the next start): %s\n" % [RT.file_path(), RT.file_path()], -20)
	_case("0.7.8's switch, then VULKAN picked again in SETTINGS within the minute, froze", vk, "12:50:00\n15\n", "", "", {}, "left alone")
	_v078("log", _sw(RT.file_path()), -5)
	_case("0.7.8's switch recognised at a start whose last session was only killed", vk, "", "", "", {}, "its reason written")
	for f in DirAccess.get_files_at(DIR_078):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(DIR_078.path_join(f)))
	_case("the next start, the 0.7.8 logs gone: VULKAN froze", vk, "13:00:00\n15\n", "", "vulkan")
	_n += 1
	var kept: Dictionary = RF._read_file(RT.file_path())
	var kept_ok: bool = RF._note_078 == "" and String(kept.get("why", "")).begins_with(RF.WHY_BACK)
	_fails += 0 if kept_ok else 1
	print("RF %s no second look once the reason was written (this start's look: \"%s\"); the reason the switch back wrote: %s" % ["OK  " if kept_ok else "FAIL", RF._note_078, kept.get("why", "")])
	_reset()
	# What headless can't fake (an AMD card, DIRECTX 12 running), and the log markers on their own:
	var auto := {"id": "vulkan", "by": "auto", "why": RF.WHY_TO_VULKAN + " x failed on DIRECTX 12 (froze)"}
	_plain("AMD card, froze on DIRECTX 12", {"froze": "froze"}, "d3d12", {}, "", "", "AMD / AMD Radeon RX 9070")
	_plain("VULKAN asked, the engine fell back to DIRECTX 12, froze", {"froze": "froze"}, "d3d12", auto, "", "", "", "d3d12")
	_plain("crashed closing the game", {"record": "0xC0000005", "doing": "closing the game"}, "d3d12", {}, "", "")
	var stop := "0xC0000409 (fast fail) in NDIV.exe 4.7.2.0 at +0x2FA4EFD, 2026-12-26 18:43:32"
	_plain("the engine stopped itself (DIRECTX 12)", {"record": stop}, "d3d12", {}, "", "")
	_plain("the engine stopped itself (the game's VULKAN)", {"record": stop}, "vulkan", auto, "", "")
	_plain("the engine stopped itself, the card had dropped out", {"record": stop, "card_lost": true}, "d3d12", {}, "", "vulkan")
	_plain("the engine stopped itself, after a freeze", {"record": stop, "froze": "froze"}, "d3d12", {}, "", "vulkan")
	_plain("the same error in the driver", {"record": stop.replace("NDIV.exe", "nvwgf2umx.dll")}, "d3d12", {}, "", "vulkan")
	_plain("a script's division by zero", {"record": "0xC0000094 (division by zero) in NDIV.exe 4.7.2.0 at +0x287B869"}, "d3d12", {}, "", "")
	_plain("another error in the game's own file", {"record": stop.replace("0xC0000409", "0xC0000005")}, "d3d12", {}, "", "vulkan")
	_plain("a kill on the game's VULKAN", {"watch": true}, "vulkan", auto, "", "")
	# AMD's Vulkan driver crashing on a picked VULKAN (0.7.11): back once, by its name in Windows' crash record only.
	var amd := "AMD / AMD Radeon RX 7900 XT"
	var hand := {"id": "vulkan", "by": "hand", "why": "picked in SETTINGS"}
	var vlk := {"froze": "froze", "record": "0xC0000005 (access violation) in amdvlk64.dll 32.0.1"}
	_plain("AMD, VULKAN picked, amdvlk64 crashed", vlk, "vulkan", hand, "", "d3d12", amd)
	_plain("AMD, VULKAN from 0.7.8 with no reason, amdvlk64 crashed", vlk, "vulkan", {"id": "vulkan", "by": "unknown"}, "", "d3d12", amd)
	_plain("AMD, VULKAN picked, froze with no record", {"froze": "froze"}, "vulkan", hand, "", "", amd)
	_plain("AMD, VULKAN picked, our own file crashed", {"record": "0xC0000005 in NDIV.exe"}, "vulkan", hand, "", "", amd)
	_plain("AMD, amdvlk64 crashed closing the game", {"record": vlk["record"], "doing": "closing the game"}, "vulkan", hand, "", "", amd)
	# (the whole way: picked, crashed, written, read back; then picked again and crashed again)
	RA.choose("vulkan")
	RF.switched_from = ""
	var e: Dictionary = vlk.duplicate()
	e["amd_before"] = RF._state("amd_vulkan") != ""
	RF._act(RF.decide(e, "vulkan", "vulkan", amd, RF._file_now(), RF._state("both_failed")), "test_amd", RF.end_text(e), RF._file_now())
	var by1 := String(RF._file_now()["by"])
	_n += 1
	var amd_ok: bool = by1 == "amd" and RF._file_now()["id"] == "d3d12" and RF.switched_from == "vulkan" and RF.amd_back and RF._state("both_failed") == ""
	_fails += 0 if amd_ok else 1
	print("RF %s AMD's switch back written and read back: %s" % ["OK  " if amd_ok else "FAIL", RF._file_now()])
	_plain("AMD, then DIRECTX 12 froze", {"froze": "froze"}, "d3d12", RF._file_now(), "", "", amd, "d3d12")
	RA.choose("vulkan")
	e["amd_before"] = RF._state("amd_vulkan") != ""
	_plain("AMD, VULKAN picked again, amdvlk64 crashed again", e, "vulkan", RF._file_now(), "", "", amd)
	_reset()
	for t in [["ERROR: DirectX 12 device removed", true], ["DXGI_ERROR_DEVICE_REMOVED", true], ["Vulkan device was lost.", true],
			["0x887A0006", true], ["RENDERER PICK ... 0x887a0005 ...", false], ["Presenting swapchain failed with error 0x80004005", false]]:
		_n += 1
		var ok: bool = RF.card_lost(t[0]) == t[1]
		_fails += 0 if ok else 1
		print("RF %s card_lost(%s) = %s" % ["OK  " if ok else "FAIL", t[0], RF.card_lost(t[0])])


## 0.7.8's switch, as it logged it (for the override file at `path`).
func _sw(path: String) -> String:
	return ("RENDERER VULKAN chosen (from the next start): %s\n" % path) \
		+ "RENDERER FALLBACK session 20261218_101500_4120 ended uncleanly on DIRECTX 12 (NVIDIA / NVIDIA GeForce RTX 4060 Laptop GPU): VULKAN from the next start\n"


## A 0.7.8 player's override file (VULKAN, no reason) and one 0.7.8 Godot log or crash report holding `lines`, from a
## session that started `ago` s before the file was written.
func _v078(kind: String, lines: String, ago: int) -> void:
	_reset()
	var cf := ConfigFile.new()
	cf.set_value("rendering", RA.KEY + ".windows", "vulkan")
	cf.set_value("rendering", RA.KEY + ".template", "vulkan")
	cf.save(RT.file_path())
	for f in DirAccess.get_files_at(DIR_078):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(DIR_078.path_join(f)))
	var t := Time.get_datetime_dict_from_unix_time(FileAccess.get_modified_time(RT.file_path()) + ago + int(Time.get_time_zone_from_system().get("bias", 0)) * 60)
	var sid := "%04d%02d%02d_%02d%02d%02d_5512" % [t.year, t.month, t.day, t.hour, t.minute, t.second]
	var body := "CRASH previous session 20261218_101500_4120 ended uncleanly: report user://crash/report_20261218_103000.txt\n%sSESSION %s  0.7.8-alpha (build e025c55+)\nMENU ready\n" % [lines, sid]
	if kind == "log":
		FileAccess.open(DIR_078.path_join("godot2026-12-18T12.00.00.log"), FileAccess.WRITE).store_string("Godot Engine v4.7.2.stable.custom_build - https://godotengine.org\n" + body)
	else:
		FileAccess.open(DIR_078.path_join("report_20261218_120500.txt"), FileAccess.WRITE).store_string(("TSF PROTOTYPE  -  CRASH REPORT\nVersion: 0.7.8-alpha (build e025c55+)\nMods: none\n"
			+ "Session: %s\nStarted: ?\n\n--- Captured errors ---\n(none captured)\n\n--- Session log tail ---\n%s\n--- Godot log tail (godot.log) ---\n%s\n") % [sid, body, body])


## A new player: no override file, no record.
func _reset() -> void:
	for p in [RT.file_path(), RF._state_path()]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	RA._picked = ""


## One previous session, faked, then a start: want = RF.switched_from after it ("" = nothing switched).
func _case(name: String, renderer: String, frozen: String, log_text: String, want: String, rec := {}, note := "") -> void:
	_n += 1
	RF.switched_from = ""
	RF._this_start = ""
	RF._start = {}  # (a new start: _at_start looks at a VULKAN with no reason again)
	RF._note_078 = ""
	RF._why_078 = ""
	var pid: int = rec.get("pid", 3900000 + _n * 4)  # (no such process)
	var sid := "20261219_0000%02d_%d" % [_n, pid]
	var lock := {"session": sid, "pid": pid, "version": "0.7.9-test", "started": "2026-12-19 00:00:00", "started_unix": Time.get_unix_time_from_system(),
		"renderer": renderer, "exe": rec.get("exe", "NDIV.exe"), "gpu": "Intel / Intel(R) Iris(R) Xe Graphics", "scene": "res://main.tscn",
		"mission": "beachhead_horde", "doing": "", "net": "solo", "watch": true}
	var path := DIR.path_join("session_%s.lock" % sid)
	FileAccess.open(path, FileAccess.WRITE).store_string(JSON.stringify(lock, "\t"))
	if frozen != "":
		FileAccess.open(DIR.path_join("session_%s.frozen" % sid), FileAccess.WRITE).store_string(frozen)
	if log_text != "":
		FileAccess.open(DIR.path_join("session_%s.log" % sid), FileAccess.WRITE).store_string("SESSION %s\n%s" % [sid, log_text])
	if rec.has("at"):  # (the lock last written just before Windows' record)
		OS.execute("powershell", ["-NoProfile", "-NonInteractive", "-Command", "(Get-Item -LiteralPath '%s').LastWriteTimeUtc = [DateTime]::Parse('%s').ToUniversalTime()"
			% [ProjectSettings.globalize_path(path), Time.get_datetime_string_from_unix_time(int(rec["at"]) - 7) + "Z"]])
	_crash._check_previous()
	var got: String = RF.switched_from
	var f: Dictionary = RF._file_now()
	var ok: bool = got == want and (note == "" or String(RF._note_078).contains(note))
	_fails += 0 if ok else 1
	print("RF %s %s: %s -> %s. %s%s. override.cfg now: %s (%s)" % ["OK  " if ok else "FAIL", name, _what(want), _what(got),
		("[%s] " % RF._note_078) if RF._note_078 != "" else "", RF._this_start, f["id"] if f["id"] != "" else "none", f["by"]])


func _plain(name: String, end: Dictionary, prev: String, file: Dictionary, both: String, want: String, gpu := "Intel / Iris Xe", now := "vulkan") -> void:
	_n += 1
	var d: Array = RF.decide(end, prev, now, gpu, file, both)
	var ok: bool = String(d[0]) == want
	_fails += 0 if ok else 1
	print("RF %s %s (plain values): want %s, got %s: %s" % ["OK  " if ok else "FAIL", name, want if want != "" else "nothing", d[0] if d[0] != "" else "nothing", d[1]])


func _what(from: String) -> String:
	return {"": "no switch", "d3d12": "switch to VULKAN", "vulkan": "switch back to DIRECTX 12"}[from]


## The newest crash Windows wrote down on this PC: {"pid", "exe", "at" (unix, UTC)}, or {} (none, or its process alive).
func _real_record() -> Dictionary:
	var out := []
	if OS.execute("wevtutil", ["qe", "Application", "/q:*[System[Provider[@Name='Application Error'] and (EventID=1000)]]", "/f:xml", "/c:1", "/rd:true"], out) != 0 or out.is_empty():
		return {}
	var ev := String(out[0])
	var rx := RegEx.create_from_string("<Data(?: [^>]*)?(?:/>|>([^<]*)</Data>)")
	var d: Array[String] = []
	for m in rx.search_all(ev):
		d.append(m.get_string(1).strip_edges())
	if d.size() < 9 or not ev.contains("SystemTime="):
		return {}
	var pid := d[8].hex_to_int()
	if SaveClear.pid_alive(pid):
		return {}
	return {"pid": pid, "exe": d[0], "at": Time.get_unix_time_from_datetime_string(ev.get_slice("SystemTime=", 1).substr(1, 19))}
