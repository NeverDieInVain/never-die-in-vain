extends "res://tools/terminal_plates.gd"
## A rough layout at true scale for a photograph an image model is to make (TSF-NET's documents): the Type-77 as it is
## in the game with 1.8 m dummies by it, from a man's eye height. Image models draw a TSF three metres tall otherwise.
##   "$G" --audio-driver Dummy --path . --resolution 1536x1024 res://tools/terminal_layout.tscn -- <out dir>

## name: [camera at, looking at, vertical field, [dummies: x, z, height scale]]  (the machine stands at 0, facing +Z)
const SHOTS := {
	"layout_work": [Vector3(-4.2, 1.55, 11.5), Vector3(-0.6, 2.9, 0.0), 42.0,
		[[-1.0, 4.6, 1.0], [1.3, 4.9, 0.62], [-5.2, 5.6, 1.0]]],
	"layout_class": [Vector3(0.6, 1.5, 33.0), Vector3(0.2, 2.3, 0.0), 24.0,
		[[-4.4, 19.0, 1.0], [-3.4, 19.1, 1.0], [-2.5, 19.0, 0.95], [-1.4, 19.2, 1.0], [-0.5, 19.0, 0.97], [0.5, 19.1, 1.0], [1.4, 19.0, 0.94], [2.5, 19.1, 1.0], [3.4, 19.0, 1.0],
		[-3.9, 20.2, 0.72], [-2.9, 20.2, 0.7], [-1.9, 20.2, 0.72], [-0.9, 20.2, 0.7], [0.1, 20.2, 0.73], [1.1, 20.2, 0.7], [2.1, 20.2, 0.72], [3.0, 20.2, 0.7]]],
}


func _ready() -> void:
	super()
	plates = []
	var floor_ := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
	floor_.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.52, 0.52, 0.5)
	floor_.material_override = fm
	add_child(floor_)
	var m: Node3D = _make("f4:0:TSF")[1]
	m.rotation.y = PI
	add_child(m)
	print("LAYOUT machine in")
	set_process(false)
	for k in 150:  # (it settles into its stand)
		await get_tree().process_frame
	print("LAYOUT settled")
	m.position.y -= _bounds(m).position.y
	for c in get_tree().root.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	for nm in SHOTS:
		var s: Array = SHOTS[nm]
		var cam := Camera3D.new()
		cam.fov = float(s[2])
		_add(cam)
		cam.look_at_from_position(s[0], s[1])
		cam.current = true
		for d in s[3]:
			var p := _man()
			p.position = Vector3(d[0], 0, d[1])
			p.scale = Vector3(1, float(d[2]), 1)
			_add(p)
		for k in 8:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out_dir, nm])
		print("saved ", nm)
		_clear()
	get_tree().quit()
