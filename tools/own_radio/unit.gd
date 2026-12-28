extends Node
## A mission maker's own radio (scripts/custom_missions/own_radio.gd): files good and bad, the checks, saving and loading.
##   tools/own_radio/test.sh unit      (it makes the files and keeps this off the player's own folder)
## Prints OWNRADIO TEST lines, then OWNRADIO UNIT: PASS / FAIL.

const Own := preload("res://scripts/custom_missions/own_radio.gd")
const Ops := preload("res://scripts/custom_missions/variant.gd")
const Audit := preload("res://scripts/custom_missions/op_audit.gd")
var bad := 0
var dir := ""
var args := {}


func ok(cond: bool, what: String) -> void:
	bad += 0 if cond else 1
	print("OWNRADIO TEST %s  %s" % ["ok" if cond else "WRONG", what])


func _ready() -> void:
	print("OWNRADIO saves in %s, missions in %s" % [OS.get_user_data_dir(), ProjectSettings.globalize_path(Ops.FOLDER)])
	_files()
	_checks()
	_round()
	print("OWNRADIO UNIT: %s" % ("PASS" if bad == 0 else "FAIL (%d)" % bad))
	get_tree().quit(1 if bad else 0)


func _in(f: String) -> Dictionary:
	var t := Time.get_ticks_msec()
	var r: Dictionary = Own.import_file(dir + "/files/" + f)
	print("    %-28s %s  (%d ms)" % [f, r.get("error", "%s s, %d bytes" % [r.get("s"), String(r.get("data", "")).length() * 3 / 4]), Time.get_ticks_msec() - t])
	return r


func _files() -> void:
	for f in ["tone16.wav", "tone8.wav", "tone24s.wav", "tonef32.wav", "tone48k.wav", "ext.wav", "stream.wav", "tone.mp3", "vbr.mp3", "low.mp3", "game.mp3", "wav_called.mp3", "mp3_called.wav"]:
		var r := _in(f)
		ok(not r.has("error") and absf(float(r["s"]) - 3.0) < 0.35 and Own._good(r["id"], Marshalls.base64_to_raw(r["data"])), "%s comes in at about 3 s" % f)
	var r30 := _in("s30.wav")
	ok(not r30.has("error") and String(r30["data"]).length() * 3 / 4 <= Own.ONE_MAX, "30 s fits")
	for f in ["long.wav", "long.mp3", "short.wav", "cut.wav", "noise.wav", "noise.mp3", "text.mp3", "empty.wav", "silent.wav", "ogg.mp3", "big.wav", "badrate.wav", "nofile.wav", "riffonly.wav"]:
		ok(_in(f).has("error"), "%s is refused" % f)
	var c := _in("cut.mp3")
	ok(c.has("error") or float(c["s"]) < 2.0, "cut.mp3: what's there, or refused")
	for g in [["loud.wav", 0], ["quiet.wav", 1]]:
		print("    level %s %.1f dB" % [g[0], Own.level(Own.make(Marshalls.base64_to_raw(_in(g[0])["data"])))])


func _doc() -> Dictionary:
	return JSON.parse_string(JSON.stringify(preload("res://tools/own_radio/op.gd").build(dir)))


## The same mission as text: its sounds named, not carried.
func _bare(d: Dictionary) -> Dictionary:
	var x := d.duplicate(true)
	for id in x["sounds"]:
		x["sounds"][id].erase("data")
	return x


func _checks() -> void:
	var d := _doc()
	for n in [["op_full.json", d], ["op_bare.json", _bare(d)], ["op_stock.json", preload("res://tools/own_radio/op.gd").build(dir, false)], ["op_late.json", preload("res://tools/own_radio/op.gd").late(dir)]]:
		var f := FileAccess.open(dir + "/" + n[0], FileAccess.WRITE)  # (for the flights: test.sh)
		f.store_string(JSON.stringify(n[1], "\t"))
	ok(Ops.check(d) == "", "the test mission is good (%s)" % Ops.check(d))
	var bads := {
		"path as a sound": func(x): x["changes"]["events"][0]["do"][0][3] = "own:../../settings.cfg",
		"res:// as a sound": func(x): x["changes"]["events"][0]["do"][0][3] = "res://audio/radio/cp_op_hold.wav",
		"user:// as a sound": func(x): x["changes"]["events"][0]["do"][0][3] = "user://settings.cfg",
		"an absolute path": func(x): x["changes"]["events"][0]["do"][0][3] = "C:/Windows/win.ini",
		"a speaker that's a path": func(x): x["changes"]["events"][0]["do"][0][1] = "@../x",
		"a sound id that's a path": func(x): x["sounds"] = {"../../x": {"name": "a", "s": 1, "data": ""}},
		"a sound that isn't one": func(x): x["sounds"] = {"0".repeat(32): 5},
		"41 sounds": func(x): x["sounds"] = {}; (func(): for i in 41: x["sounds"]["%032x" % i] = {"name": "a", "s": 1.0, "data": ""}).call(),
		"too much sound": func(x): x["sounds"] = {}; (func(): for i in 12: x["sounds"]["%032x" % i] = {"name": "a", "s": 1.0, "data": "A".repeat(400000)}).call(),
		"a face that's a path": func(x): x["changes"]["radio"]["speakers"]["kaji"]["face"] = "../../x",
		"a role there isn't": func(x): x["changes"]["radio"]["speakers"]["kaji"]["role"] = "king",
		"no name": func(x): x["changes"]["radio"]["speakers"]["kaji"]["name"] = String.chr(0x200B),
		"a CP who isn't there": func(x): x["changes"]["radio"]["cp"] = "nobody",
		"radio isn't an object": func(x): x["changes"]["radio"] = [1],
		"a number for a sound": func(x): x["changes"]["events"][0]["do"][0][3] = {"a": 1},
	}
	for k in bads:
		var x := d.duplicate(true)
		bads[k].call(x)
		var e := Ops.check(x)
		ok(e != "", "refused: %s (%s)" % [k, e.left(90)])
		ok(not Audit.audit(x)["problems"].is_empty(), "and TEST says so")
	ok(Own.clean("[b]Hi[/b]\n" + String.chr(0x202E) + "there\t" + String.chr(7), 40) == "(b)Hi(/b) there", "text cleaned: " + Own.clean("[b]Hi[/b]\n" + String.chr(0x202E) + "there\t" + String.chr(7), 40))
	var a: Dictionary = Audit.audit(d)
	ok(a["problems"].is_empty(), "TEST: nothing to fix")
	var w := func(x) -> String: return "\n".join(PackedStringArray(Audit.audit(x)["warnings"].map(func(q): return "%s: %s" % [q["path"], q["warning"]])))
	print("    " + w.call(d).replace("\n", "\n    "))
	var x := d.duplicate(true)
	x["sounds"][x["sounds"].keys()[0]]["data"] = ""
	ok(w.call(x).contains("isn't in this file"), "a missing sound is said")
	x = d.duplicate(true)
	x["sounds"][x["sounds"].keys()[0]]["data"] = Marshalls.raw_to_base64("RIFF".to_ascii_buffer() + PackedByteArray([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]))
	ok(w.call(x).contains("damaged"), "a damaged sound is said")
	Own.hold(x)
	ok(Own.bank.size() == Own.wanted.size() - 1, "and only the good ones are held (%d of %d)" % [Own.bank.size(), Own.wanted.size()])
	x = d.duplicate(true)
	x["changes"]["events"][0]["do"].push_front(["win"])
	ok(w.call(x).contains("never"), "a line after the end is said")
	x = d.duplicate(true)
	x["changes"]["events"][0]["do"][0][1] = "@gone"
	ok(w.call(x).contains("speaker"), "a speaker who's gone is said")


func _round() -> void:
	var d := _doc()
	var p: String = Ops.save_doc(d)
	print("    saved %s" % ProjectSettings.globalize_path(p))
	ok(Ops.load_doc(p) == JSON.parse_string(JSON.stringify(d)), "saved and loaded the same, sounds and all")
	Own.want({})
	Own.hold(Ops.load_doc(p))
	ok(Own.wanted.size() > 1 and Own.bank.size() == Own.wanted.size(), "a copy of the file alone has its sounds (%d)" % Own.bank.size())
	for f in DirAccess.get_files_at("res://tools/mission_kit/op_examples"):
		if f.ends_with(".json"):
			var o: Dictionary = Ops.load_doc("res://tools/mission_kit/op_examples/" + f)
			var q: String = Ops.save_doc(o, "user://operations/old.json")
			ok(Ops.check(o) == "" and FileAccess.get_file_as_string(q) == JSON.stringify(o, "\t") and not o.has("sounds") and not o["changes"].has("radio"), "%s: as before" % f)
	var s: String = Ops.FOLDER + "/huge.json"
	var h := FileAccess.open(s, FileAccess.WRITE)
	h.store_buffer(PackedByteArray([123]))
	h.seek(Own.FILE_MAX + 10)
	h.store_8(125)
	h.close()
	ok(Ops.load_doc(s).is_empty(), "a file over %d MB isn't read" % (Own.FILE_MAX / 1048576))
	DirAccess.remove_absolute(s)
