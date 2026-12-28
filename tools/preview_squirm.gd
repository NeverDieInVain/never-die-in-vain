extends Node
## Tests: the pilot figure's "squirm" (PilotFigure, in a BETA's grip) against the old sine "flail"
## it replaced, as joint-angle traces: a real figure stepped at 60 fps for 10 s, its fight
## (squirm_k) running down from 1 to 0.45 as the scenes do. Writes CSV (t, then old / new: left
## arm swing, left thigh, torso twist, head turn, in rad) to the path given, for a plot.
##   godot --headless --path . res://tools/preview_squirm.tscn -- <out.csv>   (a scene: the autoloads load)


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out := String(args[0]) if not args.is_empty() else "user://squirm.csv"
	var fig := PilotFigure.make({})
	fig.anim = "squirm"
	fig.squirm_seed = 17.0
	add_child(fig)
	var rows := PackedStringArray(["t,old_arm,old_thigh,old_twist,old_head,new_arm,new_thigh,new_twist,new_head,new_effort"])
	var dt := 1.0 / 60.0
	var n := 600
	for i in n:
		var t := (i + 1) * dt
		fig.squirm_k = lerpf(1.0, 0.45, float(i) / n)
		fig._process(dt)
		# the old "flail" (and BreachScene's own copy of it), as it was
		var o_arm := sin(t * 19.0) * 1.6 - 1.0
		var o_thigh := sin(t * 15.0) * 0.9
		var o_twist := 0.3 * sin(t * 8.0)
		var o_head := sin(t * 13.0) * 0.5
		rows.append("%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f" % [t, o_arm, o_thigh, o_twist, o_head,
			fig.arm_l.rotation.x, fig.thigh_l.rotation.x, fig.torso.rotation.y, fig.head.rotation.y,
			PilotFigure.squirm_effort(fig._t, fig.squirm_seed, fig.squirm_k)])
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string("\n".join(rows) + "\n")
	f.close()
	print("SQUIRM traces: %d rows -> %s" % [n, out])
	get_tree().quit()
