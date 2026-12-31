extends Node
## XINBA'S MOD, BUILT IN: his racks and their fired missiles in the machine's own colours, whatever the pattern (NDIV-A1), headless, on a test account:
##   godot --headless --audio-driver Dummy --path . res://tools/xinba_rack_paint.tscn -- --xinba=on
## Each rack in each pattern through the hangar's own repaint (LoadoutEditor.set_liv). XBP PASS / FAIL.

const RACK_PAINT := preload("res://scripts/xinba/research/RackPaint.gd")
const FLIGHT_PAINT := preload("res://scripts/xinba/research/FlightPaint.gd")
const RACKS := ["phenix", "pod16", "mltms18", "aim54cpp", "r376m"]
const COATS := [["#3f5a3c", "#20262b"], ["#8a3b2e", "#c9b26a"]]  # (main, trim: two, so each pattern is also repainted in place)


class Shot:  # (what FlightPaint.launch reads of a fired missile)
	var mdl := -1
	var pk := {"model": ""}
	var pos := Vector3.ZERO
	var vel := Vector3.FORWARD


class Launcher:  # (and of its launcher)
	var integrated := false
	var model
	var w


var world_root: Node3D  # (FlightPaint hangs the missile's body here)
var fails: Array = []
var n := 0


func check(ok: bool, what: String) -> void:
	n += 1
	if not ok:
		print("XBP FAIL  ", what)
		fails.append(what)


func _ready() -> void:
	world_root = Node3D.new()
	add_child(world_root)
	await get_tree().process_frame
	check(Pilots.ACCOUNT_FILE != "user://account.json", "a test account")
	if not Pilots.has_pilot():
		Pilots.create("Test Pilot", "TEST", {})
	Pilots.grant_unlock("test:none", "test")
	get_node("/root/Xinba").start()
	await get_tree().process_frame
	var ac = get_node("/root/Xinba/XinbaResearch").account
	ac.sync_native()
	ac._gates(true)
	Pilots.grant_unlock("tech:" + String(ac.tech_ids.tsf["f15"]), "test")
	for r: String in RACKS:
		Pilots.grant_unlock("tech:" + String(Equipment.item("racks", r).get("requires_tech", "")), "test")
	ac.sync_native()
	ac._gates(true)
	MechModel.style_default = "f15"
	var ed := LoadoutEditor.new(Pilots.livery(), 4)
	add_child(ed)
	# (the hangar opens on the F-15's factory paint until the livery is changed under it: the racks keep that)
	ed.set_liv(Livery.normalize({"rack": RACKS[0]}))
	for i in 8:
		await get_tree().process_frame
	var stock: Dictionary = RACK_PAINT.Factory.PAINT["f15"]
	check(RACK_PAINT.palette(ed.mech) == [Color(stock.lt), Color(stock.dk)], "the hangar's factory paint")
	for r: String in RACKS:
		for pat: String in Livery.PATTERNS:
			for c: Array in COATS:
				await _coat(ed, r, pat, c)
	_marker(ed.mech)
	print("XBP %d checks  %s" % [n, "PASS" if fails.is_empty() else "FAIL: %d" % fails.size()])
	get_tree().quit(0 if fails.is_empty() else 1)


func _coat(ed: LoadoutEditor, r: String, pat: String, c: Array) -> void:
	ed.set_liv(Livery.normalize({"main": c[0], "trim": c[1], "pattern": pat, "rack": r}))
	for i in 8:  # (the racks are painted by his per-frame pass)
		await get_tree().process_frame
	var m := ed.mech
	var what := "%s %s %s" % [r, pat, c[0]]
	var pal: Array = RACK_PAINT.palette(m)
	var want := [Color(c[0]), Color(c[1])]
	var arm := {}
	var stamped := 0
	for i in 2:
		var rack := (m.style_state["v3_pads"][i] as Node).get_node_or_null("PauldronRack%d" % i)
		if rack == null or not rack.has_meta(RACK_PAINT.STAMP):
			continue
		stamped += 1
		for part: MeshInstance3D in rack.find_children("*", "MeshInstance3D", true, false):
			if String(part.name).get_slice("_", String(part.name).count("_")) in ["armor", "round"] and part.material_override is BaseMaterial3D:
				arm[(part.material_override as BaseMaterial3D).albedo_color.to_html(false)] = true
	var fired := _fired(m, r, want[0])
	print("XBP %-9s %-8s palette %s  racks painted %d, armour %s, missile %s" % [r, pat, pal.map(func(k): return k.to_html()), stamped, arm.keys(), fired])
	check(pal == want, what + ": palette is the livery's main and trim")
	check(stamped == 2 and arm.keys() == [want[0].to_html(false)], what + ": both racks' armour in the main colour")
	check(fired, what + ": the fired missile's body in the main colour")


## A missile launched with his own code: is its body the machine's colour, and never plain white?
func _fired(m: MechModel, r: String, main: Color) -> bool:
	var rack := Launcher.new()
	rack.model = m
	rack.w = self
	var a := {"id": r, "p": Shot.new()}
	var fp = FLIGHT_PAINT.new()
	fp.launch(rack, a)
	if not a.has("flight_body"):
		return false
	var cols: PackedColorArray = (a.flight_body.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	fp.retire(a)
	var has := false
	for k in cols:
		if k.is_equal_approx(Color.WHITE):
			return false
		has = has or absf(k.r - main.r) + absf(k.g - main.g) + absf(k.b - main.b) < 0.02
	return has


## Each colour looked at on its own, and the factory's paint as it is.
func _marker(m: MechModel) -> void:
	var camo := Color(1, 1, 1, 0.5)
	var red := Color(0.5, 0.1, 0.1)
	var main := Livery.col(m.livery, "main")
	var trim := Livery.col(m.livery, "trim")
	for k: Array in [[camo, red, main, red], [red, camo, red, trim], [camo, camo, main, trim], [Color.WHITE, red, Color.WHITE, red]]:
		m.style_state["v3_P"] = {"lt": k[0], "dk": k[1]}
		check(RACK_PAINT.palette(m) == [k[2], k[3]], "marker %s / %s" % [k[0], k[1]])
	var paint: Dictionary = RACK_PAINT.Factory.PAINT
	for st: String in paint:
		var f := FactoryModel.new()
		f.id = st
		f.set_meta(RACK_PAINT.Factory.META, [])
		check(RACK_PAINT.palette(f) == [Color(paint[st].lt), Color(paint[st].dk)], "%s: the factory's paint" % st)


class FactoryModel:
	extends RefCounted
	var id := ""
	var livery := {"main": "#112233", "trim": "#445566", "pattern": "stripes"}
	var style_state := {"v3_P": {"lt": Color(1, 1, 1, 0.5), "dk": Color.RED}}
	func style_id() -> String:
		return id
