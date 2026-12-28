extends SceneTree
## THE HIVE'S TUNNELS (docs/maps/hive_tunnels.md): the tunnel zone's terrain files. The stab has no terrain: its floors
## are the layout's own (HiveTunnels.floor_at through Terrain.ground), so the heightmap is a flat bed far under every
## tunnel (BED, never drawn: HiveTunnels hides the terrain view) and the zone map flat (no detail bumps), nothing else.
## Writes data/zones/hive_tunnels_h.bin and hive_tunnels_map.bin (the formats Terrain.set_zone reads).
##
##   godot --headless --path . -s tools/gen_hive_tunnels_bins.gd

const N := 1025
const BED := -1200.0


func _init() -> void:
	var h := PackedFloat32Array()
	h.resize(N * N)
	h.fill(BED)
	_write("res://data/zones/hive_tunnels_h.bin", h.to_byte_array())
	var m := PackedByteArray()
	m.resize(N * N * 4)
	m.fill(0)
	for k in N * N:
		m[k * 4] = 255
	_write("res://data/zones/hive_tunnels_map.bin", m)
	print("HIVE TUNNELS bins written (bed at %.0f m)" % BED)
	quit()


func _write(path: String, bytes: PackedByteArray) -> void:
	var f := FileAccess.open_compressed(path, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	f.store_buffer(bytes)
	f.close()
