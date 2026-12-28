extends SceneTree
## THE CITY LAB (the Developer 2026-11-18: the city planner's test ground, scripts/city_plan.gd): its terrain files.
## Steep ground to build on (step 4): flat at BED in the south, the north rising RISE m from z -150 to 350 (smoothstep), and a
## hill's shoulder in the north-east (HILL m at (330, 260), ~150 m wide: up to ~20% under the city); the zone map flat (no detail bumps), nothing else.
## Writes data/zones/city_lab_h.bin and city_lab_map.bin (the formats Terrain.set_zone reads).
##
##   godot --headless --path . -s tools/gen_city_lab_bins.gd

const N := 1025
const SIZE := 32000.0
const BED := 20.0
const RISE := 30.0
const HILL := 45.0


func _init() -> void:
	var h := PackedFloat32Array()
	h.resize(N * N)
	var cell := SIZE / (N - 1)
	for j in N:
		var z := -SIZE * 0.5 + j * cell
		for i in N:
			var x := -SIZE * 0.5 + i * cell
			var rise := RISE * smoothstep(-150.0, 350.0, z)
			var hill := HILL * exp(-(pow(x - 330.0, 2.0) + pow(z - 260.0, 2.0)) / (2.0 * 150.0 * 150.0))
			h[j * N + i] = BED + rise + hill
	_write("res://data/zones/city_lab_h.bin", h.to_byte_array())
	var m := PackedByteArray()
	m.resize(N * N * 4)
	m.fill(0)
	for k in N * N:
		m[k * 4] = 255
	_write("res://data/zones/city_lab_map.bin", m)
	print("CITY LAB bins written (bed %.0f m, the north +%.0f m, the hill +%.0f m)" % [BED, RISE, HILL])
	quit()


func _write(path: String, bytes: PackedByteArray) -> void:
	var f := FileAccess.open_compressed(path, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	f.store_buffer(bytes)
	f.close()
