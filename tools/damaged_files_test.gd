extends SceneTree
## A really damaged encrypted pack (made here, one file good and one with its bytes spoiled) read by the engine: the damaged
## one gives an empty node, Crash hears of it and the menu's notice is set; the good one sets nothing. tools/damaged_files_test.sh runs it.

const DIR := "user://test_saves/damaged_files_test"


func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	var crash := root.get_node("Crash")
	var gf: GDScript = load("res://scripts/game_files.gd")
	var here := ProjectSettings.globalize_path(DIR)
	DirAccess.make_dir_recursive_absolute(here)
	var mark := []
	var pk := PCKPacker.new()
	var pck := here.path_join("t.pck")
	var ok := pk.pck_start(pck, 32, "0".repeat(64), false) == OK  # (this engine's own key is all zeros)
	for n in ["good", "bad"]:
		var box := Node3D.new()
		box.name = "Box" + n
		var ps := PackedScene.new()
		ps.pack(box)
		box.free()
		ok = ResourceSaver.save(ps, here.path_join(n + ".tscn")) == OK and ok
		ok = pk.add_file("res://dmg_test/%s.tscn" % n, here.path_join(n + ".tscn"), true) == OK and ok
		mark.append(FileAccess.get_md5(here.path_join(n + ".tscn")).hex_decode())
	ok = pk.flush() == OK and ok
	var raw := FileAccess.get_file_as_bytes(pck)
	var at := -1  # (each encrypted file starts with its MD5, its length and its IV: 40 bytes)
	for i in raw.size() - 16:
		if raw[i] == mark[1][0] and raw.slice(i, i + 16) == mark[1]:
			at = i
			break  # (the pack's own list, at its end, has the MD5 too)
	for i in 16:
		raw[at + 40 + i] = 0
	FileAccess.open(pck, FileAccess.WRITE).store_buffer(raw)
	ok = ok and at > 0 and ProjectSettings.load_resource_pack(pck)
	_say("the pack is made and mounted", ok)
	var g: Node = gf.model("res://dmg_test/good.tscn")
	_say("the good file loads, nothing said", g.name == "Boxgood" and crash.damaged_file == "")
	var b: Node = gf.model("res://dmg_test/bad.tscn")
	_say("the damaged one is an empty node", b != null and b.name != "Boxbad")
	_say("the engine's own error reached Crash (%s)" % crash.damaged_file, crash.damaged_file == "res://dmg_test/bad.tscn")
	g.free()
	b.free()
	# the next start after a crash: the file its report names is read again
	for n in ["bad", "good"]:
		crash.damaged_file = ""
		crash._reread_damaged("...\nERROR: %sres://dmg_test/%s.tscn\" from pack \"x\" due to error \"File corrupt\".\n..." % [crash.DAMAGED, n])
		_say("a crash report naming the %s file: %s" % [n, "said" if n == "bad" else "nothing said"], (crash.damaged_file != "") == (n == "bad"))
	quit()


func _say(what: String, ok: bool) -> void:
	print("DAMAGED %s  %s" % ["PASS" if ok else "FAIL", what])
