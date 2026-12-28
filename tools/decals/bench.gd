extends Node3D
## What the TSFs' decals cost to draw: eight machines walking in view, the same frames with no decals, the slots' quads as they
## were built before 0.7.6, the same slots now, and 16 placed on each (8 of them a player's own images); turn about, 120 frames
## at a time, so whatever else the PC is doing falls on all four alike.
##   godot --path . --resolution 1280x720 --position 1900,600 --disable-vsync --audio-driver Dummy res://tools/decals/bench.tscn -- --decal-bench [style=f4] [rounds=10] [near=26]
## Prints a line a way: the median frame (ms), the GPU's and the render CPU's time, draw calls, objects.

const N := 8
const WAYS := ["none", "slots before", "slots now", "16 placed"]
var style := "f4"
var rounds := 10
var near := 26.0
var mechs: Array[MechModel] = []
var way := -1
var f := 0
var round_ := 0
var got := {}
var _t := 0
var _base: Array[Vector3] = []


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("style="):
			style = a.substr(6)
		elif a.begins_with("rounds="):
			rounds = int(a.substr(7))
		elif a.begins_with("near="):
			near = float(a.substr(5))
	var own := []
	for k in 8:
		var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
		for y in 128:
			for x in 128:
				img.set_pixel(x, y, Color(x / 128.0, y / 128.0, k / 8.0, 1.0 if Vector2(x - 64, y - 64).length() < 60 else 0.0))
		var id := DecalImages.id_of(img)
		DecalImages._mine[id] = img
		own.append("c:" + id)
	var liv := Livery.normalize({"decals": {"l_shoulder": "insignia", "r_shoulder": "number", "chest": "star", "back": "frog", "l_leg": "tally", "r_leg": "hinomaru"}})
	for i in N:
		var m := MechModel.new(Color.WHITE, Color.WHITE, true, liv, 1 + i, style)
		_base.append(Vector3((i % 4 - 1.5) * 15.0, 0, -(i / 4) * 18.0))
		m.position = _base[i]
		m.rotation.y = PI
		m.grounded = true
		add_child(m)
		mechs.append(m)
	for m in mechs:  # (16, spread over the machine)
		var list := []
		for part: String in ["torso", "padl", "padr", "forel", "forer", "thighl", "thighr", "shinl", "shinr", "unitl", "unitr"]:
			for way_: Vector3 in [Vector3(0, 0, -1), Vector3(0, 0, 1)]:
				var h := TsfDecals.hit(m, part, (TsfDecals.geo(m, part)["box"] as AABB).get_center() + way_ * 9.0, -way_)
				if not h.is_empty() and list.size() < 16:
					list.append(TsfDecals.clean_mark({"d": own[list.size() / 2] if list.size() % 2 == 0 else TsfDecals.builtin()[list.size()], "p": part, "at": TsfDecals.arr(h["at"]), "n": TsfDecals.arr(way_), "r": 10.0, "s": 1.0}))
		m.set_meta("list", list)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 200, 0)
	add_child(sun)
	var cam := Camera3D.new()
	add_child(cam)
	cam.look_at_from_position(Vector3(0, 16, near), Vector3(0, 8, -9))
	cam.current = true
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	for w in WAYS:
		got[w] = {"ms": [], "gpu": [], "cpu": [], "draws": 0, "objs": 0}
	_next()


func _next() -> void:
	way = (way + 1) % WAYS.size()
	if way == 0:
		round_ += 1
	for m in mechs:
		TsfDecals.clear(m)
		for g in m.find_children("*", "MeshInstance3D", true, false):
			if (g as MeshInstance3D).mesh == Livery.quad():
				g.free()
		m.livery.erase("marks")
		match WAYS[way]:
			"slots before":
				TsfDecals._old = 1
				MechV3.build_decals(m)
				TsfDecals._old = 0
			"slots now":
				TsfDecals.build(m)
			"16 placed":
				m.livery["marks"] = {style: m.get_meta("list")}
				TsfDecals.build(m)
	f = 0


func _process(_dt: float) -> void:
	var now := Time.get_ticks_usec()
	for i in N:
		var a := now / 1.0e6 * 2.0 + i
		mechs[i].position = _base[i] + Vector3(sin(a), 0, cos(a)) * 3.0
	f += 1
	if f > 20 and round_ > 1:  # (the first round warms everything up)
		var g: Dictionary = got[WAYS[way]]
		var vp := get_viewport().get_viewport_rid()
		(g["ms"] as Array).append((now - _t) / 1000.0)
		(g["gpu"] as Array).append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
		(g["cpu"] as Array).append(RenderingServer.viewport_get_measured_render_time_cpu(vp))
		g["draws"] = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		g["objs"] = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
	_t = now
	if f >= 120:
		if round_ > rounds and way == WAYS.size() - 1:
			for w: String in WAYS:
				var g: Dictionary = got[w]
				print("DECAL BENCH %s  %-13s frame %.3f ms   gpu %.3f ms   render cpu %.3f ms   draws %d   objects %d" % [RenderingServer.get_current_rendering_method(), w, _mid(g["ms"]), _mid(g["gpu"]), _mid(g["cpu"]), g["draws"], g["objs"]])
			var n := 0
			for mi in mechs[0].style_state["decal_mis"]:
				n += (mi as MeshInstance3D).mesh.get_faces().size() / 3
			print("DECAL BENCH 16 placed: %d marks, %d meshes and %d triangles a machine" % [(mechs[0].get_meta("list") as Array).size(), mechs[0].style_state["decal_mis"].size(), n])
			get_tree().quit()
			return
		_next()


func _mid(a: Array) -> float:
	a.sort()
	return a[a.size() / 2] if not a.is_empty() else 0.0
