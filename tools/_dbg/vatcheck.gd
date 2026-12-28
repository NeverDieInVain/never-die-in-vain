extends SceneTree
func _init() -> void:
	var vat := Vat.fetch("grappler")
	var raw := FileAccess.get_file_as_bytes("res://builds/vatpacks/grappler_v3/pos.bin").to_float32_array()
	var n := int(vat["info"]["vertex_count"])
	for fr in [0, 164 + 10, 164 + 20, 106 + 10]:
		var p := Vat.frame_positions(vat, fr)
		var worst := 0.0
		var wi := -1
		var bad := 0
		for i in n:
			var s: int = (int(fr) * n + i) * 3
			var q := Vector3(raw[s], raw[s + 1], raw[s + 2])
			var d := p[i].distance_to(q)
			if d > 0.05:
				bad += 1
			if d > worst:
				worst = d
				wi = i
		print("VATCHK frame %d: worst %.3f m at vertex %d, %d of %d off by > 5 cm" % [fr, worst, wi, bad, n])
	quit()
