extends Node3D
## The rear base's props, old (base_meshes.gd's flat-colour builders, left) and the base kit's (right), side by side
## from the front three-quarter, one PNG a prop. Windowed, self-quitting:
##   godot --path . res://tools/base_prop_shots.tscn -- --shots=DIR

# [type, data, gap between the pair (m), camera distance, look height]
const PROPS := [
	["container", {"n": 3}, 22.0, 30.0, 2.5],
	["bowser", {}, 9.0, 16.0, 1.6],
	["generator", {}, 9.0, 10.0, 1.0],
	["shed", {"len": 26.0, "h": 13.0}, 34.0, 52.0, 6.0],
	["water_tower", {"h": 20.0}, 16.0, 46.0, 13.0],
	["radar", {}, 14.0, 26.0, 6.0],
	["sign", {"col": "#c8302a"}, 4.0, 7.0, 2.2],
	["sign", {"col": "#e8e6dc", "n": "4"}, 4.0, 7.0, 2.2],
]

const BM := preload("res://scripts/base_meshes.gd")
const DM := preload("res://scripts/defence_meshes.gd")
const MB := DM.MB


func _ready() -> void:
	var shots := "user://"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots = a.substr(8)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.62, 0.7)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.63, 0.68)
	env.environment.ambient_light_energy = 0.6
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 35, 0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(4000, 400)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.36, 0.35, 0.32)
	ground.material_override = gm
	add_child(ground)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var b := MB.new()
	var kb := BaseKit.Batch.new()
	var solids := []
	for i in PROPS.size():
		var pr: Array = PROPS[i]
		var x := i * 120.0
		BM.prop(b, pr[0], pr[1], Vector3(x - pr[2] * 0.5, 0, 0), 0.0, rng, solids)
		BaseKit.prop(kb, pr[0], pr[1], Vector3(x + pr[2] * 0.5, 0, 0), 0.0)
	var old := MeshInstance3D.new()
	old.mesh = b.commit()
	old.material_override = DM.material("metal")
	add_child(old)
	kb.build(self, true)
	var cam := Camera3D.new()
	add_child(cam)
	cam.fov = 50
	for i in PROPS.size():
		var pr: Array = PROPS[i]
		var tgt := Vector3(i * 120.0, pr[4], 0)
		cam.look_at_from_position(tgt + Vector3(pr[3] * 0.35, pr[3] * 0.35, -pr[3]), tgt)
		for f in 8:
			await get_tree().process_frame
		var nm := "%s%s" % [pr[0], ("_" + String(pr[1].get("col", "")).trim_prefix("#")) if pr[0] == "sign" else ""]
		get_viewport().get_texture().get_image().save_png(shots.path_join("prop_%s.png" % nm))
		print("PROPSHOT ", nm)
	get_tree().quit()
