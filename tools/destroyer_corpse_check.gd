extends SceneTree
## Destroyer-class corpse wounds (the Developer's LASERJAGD notes 2026-10-21 #13: "destroyers still have their ribs
## and bones high up from their corpses"). For each corpse variant, every wound / shell point as laid on the dead
## pose (BetaMeshes._destroyer_dead_vat's lay, logged in BetaMeshes.wound_log), and how far it sits off the dead
## body (its nearest vertex of the death's last frame):
##   before: as it was laid till 2026-10-22, every point carried by the mesh's LAST vertex's death motion (the
##           per-group vertex lists were empty: by_g), so it stayed about where it stood alive;
##   after:  carried by its own nearest vertex of its group, the gap capped at BetaMeshes.D_WOUND_SNAP (1.5 m).
## Headless:  godot --headless --audio-driver Dummy --path . -s tools/destroyer_corpse_check.gd [-- --csv=<file>]
## Prints DCORPSE lines and DCORPSE VERDICT PASS / FAIL (after: no point more than 2 m off the dead body).


func _init() -> void:
	# (the game's scripts loaded at run time, after the first frame: in -s mode the autoloads (Net...) they name aren't
	# registered while this script compiles)
	await process_frame
	var BM = load("res://scripts/beta_meshes.gd")
	var VT = load("res://scripts/vat.gd")
	var csv := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--csv="):
			csv = a.substr(6)
	var vat: Dictionary = BM.destroyer_vat()
	if vat.is_empty():
		print("DCORPSE no Destroyer VAT (the procedural model): nothing to check")
		quit()
		return
	var mesh0: ArrayMesh = vat["mesh"]
	var rest: PackedVector3Array = mesh0.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var death: Dictionary = VT.cycle_info(vat, "death")
	var fin: PackedVector3Array = VT.frame_positions(vat, int(death["start"]) + int(death["frames"]) - 1)
	var last := rest.size() - 1
	var rows := ["variant,point,group,before_off_body_m,after_off_body_m,before_y,after_y"]
	var ok := true
	for v in 5:
		BM.wound_log_on = true
		BM.wound_log = []
		BM.destroyer_dead(v)
		BM.wound_log_on = false
		var bmax := 0.0
		var amax := 0.0
		var k := 0
		for e in BM.wound_log:
			var p: Vector3 = e[0]
			var best := int(e[3])
			var before := p + fin[last] - rest[last]
			var after: Vector3 = fin[best] + (p - rest[best]).limit_length(float(BM.D_WOUND_SNAP))
			var bo := _off(fin, before)
			var ao := _off(fin, after)
			bmax = maxf(bmax, bo)
			amax = maxf(amax, ao)
			rows.append("%d,%d,%d,%.3f,%.3f,%.3f,%.3f" % [v, k, int(e[1]), bo, ao, before.y, after.y])
			k += 1
		print("DCORPSE variant %d: %d points; furthest off the dead body: before %.2f m, after %.2f m" % [v, k, bmax, amax])
		if amax > 2.0:
			ok = false
	if csv != "":
		var f := FileAccess.open(csv, FileAccess.WRITE)
		if f:
			f.store_string("\n".join(rows) + "\n")
			f.close()
	print("DCORPSE VERDICT %s" % ("PASS" if ok else "FAIL"))
	quit()


## How far q is from the nearest vertex of the dead body.
func _off(fin: PackedVector3Array, q: Vector3) -> float:
	var bd := INF
	for f in fin:
		bd = minf(bd, f.distance_squared_to(q))
	return sqrt(bd)
