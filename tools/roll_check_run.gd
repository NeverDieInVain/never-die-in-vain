extends Node
## tools/roll_check.gd's checks (apart: it names the game's autoloads and classes).
const Ops := preload("res://scripts/custom_missions/variant.gd")
var bad := 0
var good := 0


func _ok(what: String, pass_: bool, more := "") -> void:
	good += int(pass_)
	bad += int(not pass_)
	if not pass_:
		print("ROLL CHECK bad: %s  %s" % [what, more])


func _ready() -> void:
	var some := {}
	for f in DirAccess.get_files_at("res://data/missions"):
		var id := f.get_basename()
		var t := SortieGen._json("res://data/missions/" + f)
		if f.get_extension() != "json" or not SortieGen.is_template(t):
			continue
		for o in SortieGen.map_options(id):
			if not bool(o["ok"]):
				continue
			for sd in 4:
				var r := SortieGen.roll(t, 1000 + sd * 77, {"zone": String(o["zone"])}, SortieGen.grade_of(id))
				r["map"] = ""
				some = r
				var e := SortieGen.roll_issue(id, bytes_to_var(var_to_bytes(r)))
				_ok("%s on %s" % [id, o["zone"]], e == "", e)
	var dirs := ["res://data/operations", "res://tools/mission_kit/op_examples"]
	var one := {}
	for dir in dirs:
		for f in DirAccess.get_files_at(dir):
			var doc: Dictionary = Ops.load_doc(dir + "/" + f) if f.get_extension() == "json" else {}
			if doc.is_empty() or Ops.check(doc) != "":
				continue
			one = Ops.roll_for(doc)
			var t0 := Time.get_ticks_usec()
			var e := SortieGen.roll_issue(String(doc["base"]), bytes_to_var(var_to_bytes(one)))
			_ok(f, e == "", e)
			print("ROLL CHECK %s %.1f ms" % [f, (Time.get_ticks_usec() - t0) / 1000.0])
	var id := String(one["mission"])
	for path in ["//host/share/a.tres", "\\\\host\\share\\a.tres", "user://a.tres", "C:/a.tres", "res://scripts/net.gd", "res://audio/../scripts/net.gd"]:
		var x := one.duplicate(true)
		x["variant"]["events"] = [{"id": "a", "when": {}, "do": [["music", path]]}]
		_ok("music " + path, SortieGen.roll_issue(id, x) != "")
	for ed in [["zone", "../../x"], ["type", "../x"], ["picks", {"start": "../../x"}], ["picks", 3], ["variant", 3], ["mission", "zz"]]:
		var x := one.duplicate(true)
		x[ed[0]] = ed[1]
		_ok("tampered %s" % str(ed), SortieGen.roll_issue(id, x) != "")
	for ed in [["luck", []], ["watch", 3], ["respawns", 100000], ["title", ""], ["nonsense", 1]]:
		var x := one.duplicate(true)
		x["variant"][ed[0]] = ed[1]
		_ok("tampered variant %s" % str(ed), SortieGen.roll_issue(id, x) != "")
	_alpha()
	print("ROLL CHECK: %s (%d good, %d bad)" % ["PASS" if bad == 0 and good > 30 else "FAIL", good, bad])
	get_tree().quit(0 if bad == 0 else 1)


## A shot through a mod's big BETA of the Tank-class kind: [it, a part, the point] (a missile's burst goes at the point).
func _alpha() -> void:
	var al := AlphaTank.new(null, Vector3(0.0, 0.0, 500.0), 0.0)
	al.mod_id = "test"
	AlphaTank.all.append(al)
	var c: Vector3 = al.centre()
	var h: Array = BigCreature.trace_marks(c + Vector3(-300, 0, 0), c + Vector3(300, 0, 0))
	_ok("a shot through a big Tank-class", h.size() == 3 and h[0] == al and h[1] is String and h[2] is Vector3, str(h))
	AlphaTank.all.erase(al)
	al.free()
