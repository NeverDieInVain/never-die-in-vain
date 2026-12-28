extends "res://tools/gore_test.gd"
## Gore.crush close-ups (the Developer 2026-11-07: soldiers run down flat by a Destroyer, not blown apart): three men in a line
## pressed flat as one went over them (left to right), from a soldier's height and from above. Saves PNGs, then quits.
## Usage: godot --path . --fixed-fps 60 res://tools/gore_crush_test.tscn -- <out dir>


func _ready() -> void:
	_bench = true  # (the parent's setup only: its own shots skipped)
	super._ready()
	_bench = false
	var a := _spot(7)
	var dir := Vector3(1, 0, 0.15).normalized()
	for k in 3:
		var p := a + Vector3(k * 2.5 - 2.5, 0, randf_range(-0.6, 0.6))
		p.y = Terrain.height(p.x, p.z)
		_at(0.2 + k * 0.08, func(): gore.crush(p, dir))
	_look(a + Vector3(-3, 3.0, 9), a)
	_shot(0.3, "crush_a_spray")
	_shot(0.9, "crush_b_settled")
	_at(1.5, func(): _look(a + Vector3(0, 14.0, 4), a))
	_shot(1.7, "crush_c_above")
	_at(2.0, func(): get_tree().quit())
