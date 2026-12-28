extends Node3D
## The TSF-NET terminal's plates (assets/terminal/beta/*.png, assets/terminal/tsf/*.png): our own in-game models at true scale on a
## light technical-plate ground with a metre ruler, the name and height under each: one per BETA class and a comparison of them
## all; each TSF you can fly from the front, the side and behind; the three generations; the weapons. Windowed, self-quitting:
##   godot --path . --resolution 1600x800 --position 1900,600 --audio-driver Dummy res://tools/terminal_plates.tscn -- <out dir> [only]
## (the heights it prints, "PLATE <plate> <label>: <h> m", are the numbers data/terminal_lore.json states)
## 2026-12-17: the current models (every class's VAT mesh with its own texture, the TSF the Type-77), what's on a plate spaced by its
## measured width so no label runs into the next, the Fort-class's head no longer cut off.

const BG := Color("f4f3ee")
const INK := Color(0.12, 0.13, 0.18)
const YAW := PI * 0.5 - 0.5  # side-on, turned a little to us
var out_dir := "assets/terminal"
var only := ""
var plates: Array = []
var pi_ := -1
var wait := 0
var stage := 0
var cur: Array = []
var items: Array = []  # [label, node]


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	if args.size() > 1:
		only = args[1]
	for d in ["/beta", "/tsf"]:
		DirAccess.make_dir_recursive_absolute(out_dir + d)
	plates = [
		["beta/overview", ["man", "soldier", "tank", "laser", "grappler", "f4", "destroyer", "heavy"]],
		["beta/soldier", ["man", "soldier"]],
		["beta/tank", ["man", "tank"]],
		["beta/grappler", ["man", "f4", "grappler"]],
		["beta/destroyer", ["man", "f4", "destroyer"]],
		["beta/laser", ["man", "laser"]],
		["beta/heavy_laser", ["man", "laser", "f4", "heavy"]],
		["beta/fort", ["man", "f4", "fort"]],
		["tsf/generations", ["man", "f4:0.35:TYPE-77 GEKISHIN", "f15:0.35:TYPE-89 KAGEROU", "t94:0.35:TYPE-94 SHIRANUI"]],
		["tsf/type77", ["man", "f4:0:FRONT", "f4:1:SIDE", "f4:2:REAR"]],
		["tsf/type89", ["man", "f15:0:FRONT", "f15:1:SIDE", "f15:2:REAR"]],
		["tsf/type94", ["man", "t94:0:FRONT", "t94:1:SIDE", "t94:2:REAR"]],
		["tsf/weapons", ["man", "gun", "gun_s", "shield", "sword"]],
	]
	if only != "":
		plates = plates.filter(func(p): return String(p[0]).contains(only))
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = BG
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.78, 0.8, 0.84)
	env.environment.ambient_light_energy = 0.75
	add_child(env)
	for l in [[Vector3(-38, -32, 0), 1.25], [Vector3(-12, 50, 0), 0.45]]:  # the key, and a low fill
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = l[0]
		sun.light_energy = l[1]
		add_child(sun)


func _make(key: String) -> Array:  # [label, node]
	match key:
		"man":
			return ["MAN", _man()]
		"soldier":
			return ["SOLDIER-CLASS", _vat("soldier", float(Swarm.SIZE_K["warrior"]))]
		"tank", "laser", "grappler", "destroyer":
			return [key.to_upper() + "-CLASS", _vat(key, float(Swarm.SIZE_K[key]))]
		"heavy":
			return ["HEAVY LASER-CLASS", _vat("heavy_laser")]
		"fort":
			return ["FORT-CLASS", _vat("fort")]
		"gun":
			return ["TYPE 87", _glb("res://assets/tsf/v3/v3_type87.glb")]
		"gun_s":
			return ["TYPE 87 SUPPORT", _glb("res://assets/tsf/v3/v3_type87_support.glb")]
		"shield":
			var sh := _glb("res://assets/tsf/k89/k89_shield_tex.glb")
			sh.set_meta("yaw", 0.0)
			sh.rotation.z = PI * 0.5  # (on its side, as long as it is)
			_paint(sh, Color(0.5, 0.52, 0.56))
			return ["TYPE-92 SHIELD", sh]
		"sword":
			var sw := _glb("res://assets/tsf/v3/v3_sword.glb")
			_paint(sw, Color(0.4, 0.43, 0.48))
			return ["TYPE-79 SWORD", sw]
	var bits := key.split(":")  # a TSF: style[:quarter turns:label]
	var liv := Livery.DEFAULT.duplicate(true)
	liv["pintle"] = "bare"
	var m := MechModel.new(Color.WHITE, Color.WHITE, true, Livery.normalize(liv), 4, bits[0])
	m.anim_lod = false
	m.throttle = 0.0
	m.thrust_dir = Vector3.ZERO
	m.grounded = true
	m.set_meta("yaw", PI + float(bits[1]) * PI * 0.5 if bits.size() > 1 else YAW)
	m.set_meta("says", "" if bits.size() > 2 else "about 18 m")  # (its antennas and pylons aren't its height: the ruler says it)
	m.ready.connect(func(): m.set_unarmed(true))
	return [bits[2] if bits.size() > 2 else "TSF (TYPE-77)", m]


## One plain colour (the game paints these in the machine's livery).
func _paint(n: Node3D, c: Color) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	for v in n.find_children("*", "MeshInstance3D", true, false):
		(v as MeshInstance3D).material_override = m


func _vat(nm: String, k := 1.0) -> Node3D:
	var mi := MeshInstance3D.new()
	mi.mesh = load("res://assets/beta/vat/%s_mesh.res" % nm)
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/plate_vat.gdshader")
	sm.set_shader_parameter("albedo_tex", load("res://assets/beta/vat/%s_albedo.res" % nm))
	mi.material_override = sm
	mi.scale = Vector3.ONE * k
	return mi


func _glb(path: String) -> Node3D:
	var n := (load(path) as PackedScene).instantiate() as Node3D
	n.set_meta("yaw", PI * 0.5)
	n.set_meta("lay", true)
	return n


## A 1.8 m figure (the scale man: the in-game infantry mesh is shader-posed, so unposed it is no measure).
func _man() -> Node3D:
	var n := Node3D.new()
	var m := _unlit(Color(0.2, 0.22, 0.28))
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	var legs := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = 0.2
	cm.height = 0.95
	legs.mesh = cm
	legs.position = Vector3(0, 0.475, 0)
	var torso := MeshInstance3D.new()
	var tm := CapsuleMesh.new()
	tm.radius = 0.24
	tm.height = 0.8
	torso.mesh = tm
	torso.position = Vector3(0, 1.2, 0)
	var head := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.12
	sp.height = 0.24
	head.mesh = sp
	head.position = Vector3(0, 1.68, 0)
	for p in [legs, torso, head]:
		p.material_override = m
		n.add_child(p)
	return n


func _clear() -> void:
	for n in cur:
		if is_instance_valid(n):
			n.queue_free()
	cur.clear()


func _add(n: Node) -> void:
	add_child(n)
	cur.append(n)


func _build(keys: Array) -> void:
	items = []
	for k in keys:
		var r := _make(k)
		(r[1] as Node3D).rotation.y = float(r[1].get_meta("yaw", YAW))
		_add(r[1])
		items.append(r)


func _unlit(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


func _box(sz: Vector3, at: Vector3, c: Color) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = _unlit(c)
	mi.position = at
	_add(mi)


func _label(txt: String, at: Vector3, pix: float, c: Color) -> Label3D:
	var lb := Label3D.new()
	lb.text = txt
	lb.font_size = 64
	lb.pixel_size = pix
	lb.modulate = c
	lb.outline_size = 0
	lb.no_depth_test = true
	lb.position = at
	_add(lb)
	return lb


## The plate laid out: each thing measured, given the width it or its label needs, standing on the line.
func _lay() -> void:
	var asp := get_viewport().get_visible_rect().size.aspect()
	var bbs := []
	var tall := 0.0
	for r in items:
		var bb := _bounds(r[1])
		bbs.append(bb)
		tall = maxf(tall, bb.size.y)
	if bool(items[-1][1].get_meta("lay", false)):
		_lay_weapons(bbs, asp)
		return
	var font := ThemeDB.fallback_font
	var many := items.size() > 5  # (a long line-up: short names, every other one a row lower, so they can be read in the window)
	var k := 0.00062 if not many else 0.00078
	if many:
		for r in items:
			r[0] = String(r[0]).trim_suffix("-CLASS").replace("TSF (TYPE-77)", "TYPE-77")
	var size := tall * 1.4
	var slots := []
	var width := 0.0
	for pass_ in 6:  # (the labels grow with the picture: settled in a few rounds)
		slots = []
		width = 0.0
		for i in items.size():
			var lw := font.get_string_size(String(items[i][0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x * size * k
			slots.append(maxf((bbs[i] as AABB).size.x, lw * (0.62 if many else 1.0)) + size * (0.02 if many else 0.06))
			width += slots[i]
		size = maxf(tall * 1.36, (width + size * 0.16) / asp)
	var pix := size * k
	var x := (size * asp - size * 0.1 - width) * 0.5
	for i in items.size():
		var n: Node3D = items[i][1]
		var bb: AABB = bbs[i]
		var cx := x + float(slots[i]) * 0.5
		n.position += Vector3(cx - bb.get_center().x, -bb.position.y, -bb.get_center().z)
		_label(("%s\n%s" % [items[i][0], n.get_meta("says", "%.1f m" % bb.size.y)]).strip_edges(), Vector3(cx, -size * (0.1 + (0.16 if i % 2 == 1 else 0.0) if many else 0.085), 60.0), pix, INK)
		print("PLATE ", plates[pi_][0], " ", items[i][0], ": ", snappedf(bb.size.y, 0.1), " m tall, ", snappedf(bb.size.x, 0.1), " across")
		x += float(slots[i])
	var step := 1.0 if size < 9.0 else (2.0 if size < 14.0 else (5.0 if size < 45.0 else 20.0))
	var h := step
	while h < size * 0.78 and h < tall * 1.6:
		_box(Vector3(size * asp, size * 0.0014, 0.05), Vector3(size * asp * 0.5, h, -60.0), Color(0.78, 0.8, 0.84))
		_label("%d m" % int(h), Vector3(size * asp - size * (0.08 if many else 0.05), h + size * 0.02, -59.0), pix * 0.85, Color(0.45, 0.47, 0.55))
		h += step
	_box(Vector3(size * asp, size * 0.005, 0.1), Vector3(size * asp * 0.5, 0, -50.0), INK)
	_cam(size, Vector3(size * asp * 0.5, minf(size * 0.3, (tall - size * 0.1) * 0.5) - (size * 0.09 if many else 0.0), 150.0))  # (a long low line-up: in the middle of the plate)


## The weapons: two rows of two, each with its length, the man by them for the scale.
func _lay_weapons(bbs: Array, asp: float) -> void:
	var size := 17.0
	var w := size * asp
	for i in items.size():
		var n: Node3D = items[i][1]
		var bb: AABB = bbs[i]
		var at := Vector2(w * 0.07, size * 0.14)
		if i > 0:
			at = Vector2(w * (0.335 if i % 2 == 1 else 0.765), size * (0.6 if i <= 2 else 0.14))
		n.position += Vector3(at.x - bb.get_center().x, at.y - bb.position.y, -bb.get_center().z)
		_label("%s   %.1f m" % [items[i][0], bb.size.x if i > 0 else bb.size.y] if i > 0 else "MAN\n1.8 m", Vector3(at.x, at.y - size * (0.055 if i > 0 else 0.07), 60.0), size * 0.00062, INK)
		print("PLATE ", plates[pi_][0], " ", items[i][0], ": ", snappedf(bb.size.x, 0.1), " m long")
	_box(Vector3(w * 0.94, size * 0.003, 0.05), Vector3(w * 0.5, size * 0.515, -60.0), Color(0.78, 0.8, 0.84))
	_cam(size, Vector3(w * 0.5, size * 0.5, 150.0))


func _cam(size: float, at: Vector3) -> void:
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = size
	cam.position = at
	cam.far = 400.0
	_add(cam)
	cam.current = true


func _process(_d: float) -> void:
	for c in get_tree().root.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false  # (the FPS readout)
	if wait > 0:
		wait -= 1
		return
	match stage:
		0:
			pi_ += 1
			if pi_ >= plates.size():
				get_tree().quit()
				return
			_build(plates[pi_][1])
			wait = 120  # (the TSF settles into its stand)
		1:
			_lay()
			wait = 6
		2:
			var f := "%s/%s.png" % [out_dir, plates[pi_][0]]
			get_viewport().get_texture().get_image().save_png(f)
			print("saved ", f)
			_clear()
			wait = 2
	stage = (stage + 1) % 3


func _bounds(n: Node) -> AABB:
	var bb := AABB()
	var first := true
	for v in n.find_children("*", "VisualInstance3D", true, false) + ([n] if n is VisualInstance3D else []):
		var vi := v as VisualInstance3D
		if not vi.is_visible_in_tree():
			continue
		var a := vi.global_transform * vi.get_aabb()
		if vi is MeshInstance3D and (vi as MeshInstance3D).mesh is ArrayMesh:
			var vs := PackedVector3Array()
			var am := (vi as MeshInstance3D).mesh as ArrayMesh
			for si in am.get_surface_count():
				var arr := am.surface_get_arrays(si)
				var idx = arr[Mesh.ARRAY_INDEX]
				var vv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				if idx != null and (idx as PackedInt32Array).size() > 0:
					for k in (idx as PackedInt32Array):
						vs.append(vv[k])
				else:
					vs.append_array(vv)
			if vs.size() > 0:
				var lo := vs[0]
				var hi := vs[0]
				for q in vs:
					lo = lo.min(q)
					hi = hi.max(q)
				a = vi.global_transform * AABB(lo, hi - lo)
		if first:
			bb = a
			first = false
		else:
			bb = bb.merge(a)
	return bb
