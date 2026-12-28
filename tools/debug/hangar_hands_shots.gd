extends Node3D
## Hangar hand-gun check: a row of default-style MechModels as the hangar builds them (fresh, livery in the
## constructor, stowed), each a different hand fit, front view. Prints each hand's visible gun meshes.
## Usage: godot --path . --resolution 2400x700 --position 1900,600 res://tools/debug/hangar_hands_shots.tscn -- shots/hangar_hands

var frames := 0
var out := "shots/hangar_hands"
var mechs: Array[MechModel] = []
var names := []


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and not args[0].begins_with("--"):
		out = args[0]
	var root := Node3D.new()
	add_child(root)
	var base := Livery.normalize({})
	var fits := {
		"default": {},
		"shield_r": {"hands": {"left": "gun", "right": "shield"}},
		"shield_l": {"hands": {"left": "shield", "right": "gun"}},
		"jian_r": {"hands": {"left": "gun", "right": "shield"}, "shield_kind": "jian"},
		"sword_r": {"hands": {"left": "gun", "right": "sword"}},
		"empty_l": {"hands": {"left": "empty", "right": "gun"}},
		"shield_sword": {"hands": {"left": "sword", "right": "shield"}},
	}
	var i := 0
	for k in fits:
		var l := Livery.apply_loadout(base, fits[k])
		if fits[k].has("shield_kind"):
			l["shield_kind"] = fits[k]["shield_kind"]
		var m := MechModel.new(Color.WHITE, Color.WHITE, true, l, 4)
		m.position = Vector3((i - (fits.size() - 1) * 0.5) * 12.0, 0, 0)
		m.rotation.y = PI
		root.add_child(m)
		mechs.append(m)
		names.append(k)
		i += 1
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 20, 0)
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.2, 0.24, 0.3)
	env.environment.ambient_light_color = Color(0.7, 0.7, 0.75)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	root.add_child(env)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 26.0
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0, 10, 60), Vector3(0, 10, 0))
	cam.current = true


func _guns(n: Node, acc: Array) -> void:
	for c in n.get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).is_visible_in_tree():
			var nm := String(c.name) + ":" + (String((c as MeshInstance3D).mesh.resource_name) if (c as MeshInstance3D).mesh else "")
			if "87" in nm or "rifle" in nm.to_lower() or "gun" in nm.to_lower():
				acc.append(nm)
		_guns(c, acc)


func _process(_d: float) -> void:
	frames += 1
	if frames == 20:
		get_viewport().get_texture().get_image().save_png(out + ".png")
		for j in mechs.size():
			var m := mechs[j]
			var rep := []
			for h in m.rifles.size():
				var acc := []
				_guns(m.rifles[h], acc)
				rep.append("hand%d vis=%s %s" % [h, m.rifles[h].is_visible_in_tree(), acc])
			if names[j] == "shield_r":
				_dump(m.forearms[1], 0)
				print("-- rifles[1]")
				_dump(m.rifles[1], 0)
			print("%s style=%s shield_side=%d fitted=%s | %s" % [names[j], m.style, m.shield_side, m.shield_fitted, rep])
		get_tree().quit()


func _dump(n: Node, d: int) -> void:
	if d > 7:
		return
	for c in n.get_children():
		if c is Node3D and (c as Node3D).is_visible_in_tree():
			var extra := ""
			if c is MeshInstance3D and (c as MeshInstance3D).mesh:
				extra = " mesh=%s aabb=%s" % [(c as MeshInstance3D).mesh.resource_name, (c as MeshInstance3D).mesh.get_aabb().size]
			print("  ".repeat(d), c.name, " ", c.get_class(), extra)
			_dump(c, d + 1)
