extends "res://tools/zone_builder.gd"
## Pre-graded Sado relief followed by the same roads, fields and walls as other zones.
var survey: PackedFloat32Array


func _base() -> void:
	var count := N*N
	hts = survey.slice(0, count)
	shore_s = survey.slice(count)
	for k in count:
		var d := shore_s[k]
		near_sea[k] = 1.0 - smoothstep(600,900,d)
		if d <= 0.0:
			continue
		var x := _x(k % N)
		var z := _z(k / N)
		var along := 0.6 * (x+3900) + 0.8 * (z-2625)
		var inland := 0.8 * (x+3900) - 0.6 * (z-2625)
		if absf(along) < 3110 and inland < -2100 and d < 1120 and hts[k] < 5.0:
			sand_m[k] = 1.0
			clear[k] = 1.0
		elif d < 65:
			clear[k] = 1.0 - smoothstep(10,65,d)
		# Keep trees and crops off the bus queues, roadblocks and terminal.
		if ((absf(x+2200)<220 and absf(z+700)<160)
				or (absf(x-4600)<1130 and absf(z+4515)<246)
				or (absf(x-2500)<410 and absf(z+2410)<160)):
			clear[k] = 1.0
			settled[k] = 1.0
