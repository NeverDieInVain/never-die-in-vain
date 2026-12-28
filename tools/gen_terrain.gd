extends SceneTree
## Bakes the 32 km test battlefield heightmap to data/terrain.bin (float32, N*N, row = z).
## Usage: godot --headless --path . -s tools/gen_terrain.gd

const N := 1025
const SIZE := 32000.0
const HALF := 16000.0

var n_low := FastNoiseLite.new()
var n_mid := FastNoiseLite.new()
var n_ridge := FastNoiseLite.new()
var n_mask := FastNoiseLite.new()


func _init() -> void:
	n_low.seed = 11
	n_low.frequency = 1.0 / 9000.0
	n_low.fractal_octaves = 3
	n_mid.seed = 23
	n_mid.frequency = 1.0 / 2200.0
	n_mid.fractal_octaves = 4
	n_ridge.seed = 37
	n_ridge.frequency = 1.0 / 5000.0
	n_ridge.fractal_octaves = 1
	n_mask.seed = 41
	n_mask.frequency = 1.0 / 11000.0
	n_mask.fractal_octaves = 2

	var t := Time.get_ticks_msec()
	var data := PackedFloat32Array()
	data.resize(N * N)
	for j in N:
		var z := -HALF + SIZE * j / (N - 1)
		var road_x: float = 900.0 * sin(z / 5200.0) + 400.0 * sin(z / 2100.0 + 1.3)  # Terrain.CORRIDOR_ROAD
		var road_h := low_h(road_x, z)
		for i in N:
			var x := -HALF + SIZE * i / (N - 1)
			data[j * N + i] = height(x, z, road_x, road_h)
	var f := FileAccess.open("res://data/terrain.bin", FileAccess.WRITE)
	f.store_buffer(data.to_byte_array())
	f.close()
	print("terrain baked in %d ms" % (Time.get_ticks_msec() - t))
	quit()


func low_h(x: float, z: float) -> float:
	return 110.0 + n_low.get_noise_2d(x, z) * 80.0


func height(x: float, z: float, road_x: float, road_h: float) -> float:
	var h := low_h(x, z)
	# Rough ground and ridgelines; the plains near the base (south) are flatter.
	var south := smoothstep(6000.0, 12000.0, z)
	h += n_mid.get_noise_2d(x, z) * lerpf(30.0, 10.0, south)
	var r := 1.0 - absf(n_ridge.get_noise_2d(x, z))
	r = r * r * r
	var mask := clampf(n_mask.get_noise_2d(x, z) * 1.6 + 0.45, 0.0, 1.0)
	h += r * 190.0 * mask * (1.0 - south * 0.8)

	# River valley running east-west.
	var river_z := 2500.0 + 1500.0 * sin(x / 4300.0)
	var dr := absf(z - river_z)
	h -= 55.0 * (1.0 - smoothstep(120.0, 700.0, dr))

	# Laser-class plateau in the north, overlooking everything.
	var dp := Vector2(x - 1500.0, z + 12000.0).length()
	var plateau := 1.0 - smoothstep(2200.0, 3600.0, dp)
	h = lerpf(h, maxf(h, 300.0 + n_mid.get_noise_2d(x, z) * 12.0), plateau)

	# Highway: flattened along a gentle low-frequency profile.
	var dx := absf(x - road_x)
	var road := 1.0 - smoothstep(16.0, 90.0, dx)
	var river_core := 1.0 - smoothstep(170.0, 300.0, dr)  # the river cuts under the road: a bridge spans it
	h = lerpf(h, road_h, road * (1.0 - plateau) * (1.0 - river_core))
	return h
