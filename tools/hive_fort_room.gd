extends Node
## Where in a Hive a Fort-class fits: HIVEFORT lines, a map of each big hall (# it fits, . floor only, blank rock). Headless:
##   godot --headless --audio-driver Dummy --path . res://tools/hive_fort_room.tscn -- --debug-scene=hive_spire_solo --invuln

const HALLS := {"spire_fork": 130.0, "spire_basin": 190.0, "spire_turn": 110.0, "spire_nursery": 260.0, "spire_reach": 110.0, "vox_core": 420.0}
var t := 0.0
var done := false


func _ready() -> void:
	if get_tree().current_scene == self:
		_go.call_deferred()


func _go() -> void:
	var tr := get_tree()
	tr.root.add_child((get_script() as GDScript).new())
	tr.change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))


func _physics_process(dt: float) -> void:
	if done or get_tree().current_scene == self or Game.player == null or Terrain.interior == null:
		return
	t += dt
	if t < 2.0:
		return
	done = true
	var sp = Terrain.interior
	for h: String in HALLS:
		var wp: Dictionary = Terrain.zone_data["waypoints"][h]
		var c := Vector3(float(wp["x"]), float(wp["y"]), float(wp["z"]))
		var r: float = HALLS[h]
		var step := r / 13.0
		var fits := 0
		print("HIVEFORT %s, a square %.0f m:" % [h, step])
		for j in range(-13, 14):
			var row := ""
			for i in range(-13, 14):
				var q := c + Vector3(i * step, 0, j * step)
				q.y = sp.floor_at(q + Vector3(0, 12, 0))
				if absf(q.y - c.y) > 25.0 or not sp.is_free(q + Vector3(0, 6, 0)):
					row += "  "
					continue
				var ok: bool = not sp.ray(q + Vector3(0, 8, 0), q + Vector3(0, FortClass.HALL_TOP, 0)).is_finite()
				for y: float in [14.0, 48.0]:
					for k in 12:
						if ok and sp.ray(q + Vector3(0, y, 0), q + Vector3(0, y, 0) + Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 12.0) * 34.0).is_finite():
							ok = false
				fits += 1 if ok else 0
				row += "# " if ok else ". "
			print("HIVEFORT   ", row)
		print("HIVEFORT %s: %d spots fit" % [h, fits])
	get_tree().quit()
