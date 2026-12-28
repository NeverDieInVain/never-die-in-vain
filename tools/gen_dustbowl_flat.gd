extends SceneTree
## THE DUSTBOWL FLAT (the Developer 2026-12-13: "a test map, perfectly flat dusbowl style"): its terrain files. Every height
## the same (the "dustbowl" block's floor in data/zones/dustbowl_flat.json), the zone map flat (no detail bumps), nothing
## else. Writes data/zones/dustbowl_flat_h.bin and dustbowl_flat_map.bin (the formats Terrain.set_zone reads).
##
##   godot --headless --path . -s tools/gen_dustbowl_flat.gd

const N := 1025


func _init() -> void:
	var zd: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/zones/dustbowl_flat.json"))
	var floor_h := float(zd["dustbowl"]["floor"])
	var h := PackedFloat32Array()
	h.resize(N * N)
	h.fill(floor_h)
	_write(String(zd["heights"]), h.to_byte_array())
	var m := PackedByteArray()
	m.resize(N * N * 4)
	m.fill(0)
	for k in N * N:
		m[k * 4] = 255
	_write(String(zd["map"]), m)
	print("DUSTBOWL FLAT bins written (%.0f m everywhere)" % floor_h)
	quit()


func _write(path: String, bytes: PackedByteArray) -> void:
	var f := FileAccess.open_compressed(path, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	f.store_buffer(bytes)
	f.close()
