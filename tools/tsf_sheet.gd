extends Node3D
## A sheet of machines as the game builds them, side by side, one row a view, at one scale (orthographic, plain light): for looking at
## a model after an export, a livery on it, or what it holds. Windowed (it renders), self-quitting:
##   godot --path . --audio-driver Dummy res://tools/tsf_sheet.tscn -- <out.png> --m=t94 --m="f4/RED ACE/guns" [--views=front,side,back]
## --m=<style>[/<livery preset>[/<what it holds>]]: "bare" (the default: nothing in its hands or on its pylons), "guns", "gun2h",
##   "shield" (left, a gun right), "sword" (right), "pylons" (87-P both, stowed), "pylons_out" (deployed forward), "over" (overhead).
## --views: front, side (its left), back, right, q (three-quarter front), qb (three-quarter back), top.
## --size=<m> the height a tile shows (22), --at=<x,y,z> its middle (0,9.6,0), --px=<tile height> (700), --wide=<tile width / height> (0.8),

const DIRS := {"front": Vector3(0, 0, -1), "side": Vector3(-1, 0, 0), "back": Vector3(0, 0, 1), "right": Vector3(1, 0, 0), "q": Vector3(-0.75, 0.25, -1),
	"qb": Vector3(-0.75, 0.25, 1), "top": Vector3(0, 1, -0.001), "low": Vector3(-0.5, -0.35, -1), "lowb": Vector3(-0.5, -0.35, 1)}

var out := "shots/tsf_sheet.png"
var views := ["front", "side", "back"]
var size_m := 22.0
var at := Vector3(0, 9.6, 0)
var px := 700
var wide := 0.8
var mechs: Array[MechModel] = []
var cams: Array[Camera3D] = []
var vps: Array[SubViewport] = []
var frames := 0


func _ready() -> void:
	var specs: Array[String] = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--m="):
			specs.append(a.substr(4))
		elif a.begins_with("--views="):
			views = Array(a.substr(8).split(","))
		elif a.begins_with("--size="):
			size_m = float(a.substr(7))
		elif a.begins_with("--px="):
			px = int(a.substr(5))
		elif a.begins_with("--wide="):
			wide = float(a.substr(7))
		elif a.begins_with("--at="):
			var v := a.substr(5).split_floats(",")
			at = Vector3(v[0], v[1], v[2])
		elif not a.begins_with("--"):
			out = a
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.55, 0.6, 0.66)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.75, 0.8, 0.9)
	e.ambient_light_energy = 0.55
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = e
	for i in specs.size():
		var p := specs[i].split("/")
		var m := _make(p[0], p[1] if p.size() > 1 else "", p[2] if p.size() > 2 else "bare")
		m.position = Vector3(i * 200.0, 0, 0)
		mechs.append(m)
	for v: String in views:
		for m in mechs:
			var vp := SubViewport.new()
			vp.size = Vector2i(int(px * wide), px)
			vp.msaa_3d = Viewport.MSAA_4X
			vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			add_child(vp)
			var c := Camera3D.new()
			c.projection = Camera3D.PROJECTION_ORTHOGONAL
			c.size = size_m
			c.far = 200.0
			vp.add_child(c)
			c.current = true
			var d: Vector3 = (DIRS.get(v, DIRS["front"]) as Vector3).normalized()
			c.look_at_from_position(m.position + at + d * 60.0, m.position + at)
			vps.append(vp)
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, 205, 0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 300.0
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20, 35, 0)
	fill.light_energy = 0.7
	add_child(fill)


func _make(style: String, scheme: String, what: String) -> MechModel:
	var liv := Livery.normalize(Livery.preset(scheme) if scheme != "" else Livery.DEFAULT).duplicate(true)
	var hands := {"left": "gun", "right": "gun", "grip": "one"}
	if what == "shield":
		hands["left"] = "shield"
	if what == "sword":
		hands["right"] = "sword"
	liv["rifle"] = "type87v3"
	liv = Livery.apply_loadout(liv, {"hands": hands})
	liv["pintle"] = "t87" if what in ["pylons", "pylons_out", "over"] else "bare"
	liv["sweep"] = "overhead" if what == "over" else "forward"
	liv["sweep_free"] = true
	var m := MechModel.new(Color.WHITE, Color.WHITE, true, liv, 4, style)
	m.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	m.anim_lod = false
	m.throttle = 0.0
	m.thrust_dir = Vector3.ZERO
	m.grounded = true
	add_child(m)
	if what == "gun2h":
		m.rifle_two_hand = true
	if what in ["pylons_out", "over"]:
		m.pintles_out = true
	m._hands_state()
	if what == "bare":
		m.set_unarmed(true)
	print("SHEET %s %s %s: style %s, livery main %s" % [style, scheme, what, m.style, liv.get("main")])
	return m


func _process(_d: float) -> void:
	frames += 1
	if frames < 240:
		return
	var w := int(px * wide)
	var img := Image.create(w * mechs.size(), px * views.size(), false, Image.FORMAT_RGB8)
	for i in vps.size():
		var t := vps[i].get_texture().get_image()
		t.convert(Image.FORMAT_RGB8)
		img.blit_rect(t, Rect2i(0, 0, w, px), Vector2i((i % mechs.size()) * w, (i / mechs.size()) * px))
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	img.save_png(out)
	print("SHEET saved ", out)
	get_tree().quit()
