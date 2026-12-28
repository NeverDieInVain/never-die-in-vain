extends Node3D
## What one TSF model draws: every GeometryInstance3D under a MechModel of a style (its path, triangles,
## material, visibility range, shadow casting), and the totals (objects, materials, triangles near / mid / far).
## The perf audit's per-model breakdown (docs/perf_audit.md, 2026-10-16). Headless is fine.
##   godot --path . --headless --audio-driver Dummy res://tools/tsf_meshinfo.tscn -- [style] [pintles] [quiet]
## Windowed, shot=<png> also saves the view (from behind the right shoulder: the pylons), wear=<0..1> the
## torso's battle damage first (A/B pictures: e.g. with and without --pylon-merge=off).

var _f := 0
var m: MechModel
var style := "k89"
var quiet := false
var shot := ""
var wear := 0.0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		style = args[0]
	quiet = "quiet" in args
	var liv := Livery.normalize(Livery.DEFAULT)
	liv["rifle"] = WeaponMeshes.DEFAULT_RIFLE
	m = MechModel.new(Color.WHITE, Color.WHITE, true, liv, 1, style)
	m.pintles_out = "pintles" in args
	add_child(m)
	var cam := Camera3D.new()
	add_child(cam)
	cam.look_at_from_position(Vector3(0, 10, 40), Vector3(0, 8, 0))
	for a in args:
		if a.begins_with("shot="):
			shot = a.substr(5)
			cam.look_at_from_position(Vector3(9, 17, 12), Vector3(0, 13, 0))
			var sun := DirectionalLight3D.new()
			sun.rotation_degrees = Vector3(-45, 150, 0)
			add_child(sun)
		elif a.begins_with("wear="):
			wear = float(a.substr(5))
	cam.current = true


func _tris(mesh: Mesh) -> int:
	var t := 0
	for s in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(s)
		var ix = a[Mesh.ARRAY_INDEX]
		t += (ix as PackedInt32Array).size() / 3 if ix != null and (ix as PackedInt32Array).size() > 0 else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return t


func _process(_dt: float) -> void:
	_f += 1
	if _f == 2 and wear > 0.0:
		m.set_damage("torso", 1.0 - wear)
	if _f < 60:
		return
	if shot != "":
		get_viewport().get_texture().get_image().save_png(shot)
	var vis := 0
	var tri_near := 0
	var tri_all := 0
	var mats := {}
	var by_kind := {}
	for g in m.find_children("*", "GeometryInstance3D", true, false):
		var gi := g as GeometryInstance3D
		var mi := gi as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var on := gi.is_visible_in_tree()
		var t := _tris(mi.mesh)
		tri_all += t
		var mat: Material = gi.material_override if gi.material_override else mi.mesh.surface_get_material(0)
		var mname := "%s#%d" % [mat.get_class() if mat else "none", mat.get_instance_id() if mat else 0]
		if on:
			vis += 1
			tri_near += t
			mats[mname] = true
			var k := String(mi.mesh.get_class())
			by_kind[k] = int(by_kind.get(k, 0)) + 1
		if not quiet:
			print("MESH %s %-60s tris %6d  surf %d  mat %s  vis_end %.0f  shadow %d  lods %d" % ["ON " if on else "off", str(m.get_path_to(gi)).right(60), t,
				mi.mesh.get_surface_count(), mname, gi.visibility_range_end, gi.cast_shadow, (RenderingServer.mesh_get_surface(mi.mesh.get_rid(), 0).get("lods", []) as Array).size()])
	print("MESHINFO %s: visible objects %d, materials %d, visible triangles %d (all built %d) by mesh class %s" % [style, vis, mats.size(), tri_near, tri_all, by_kind])
	get_tree().quit()
