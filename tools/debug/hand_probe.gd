extends Node3D
## Prints a model's finger-hand grip numbers (TsfHands): the fist's hole in the hand, the grip turn, the weapons' offset.
##   godot --path . --headless res://tools/debug/hand_probe.tscn -- <style>
func _ready() -> void:
	var st := "f4"
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			st = a
	var m := MechModel.new(Color.WHITE, Color.WHITE, true, Livery.normalize(Livery.DEFAULT), 4, st)
	var rt := String(m.livery.get("rifle", MechV3.RIFLE))
	for k in ["l", "r"]:
		var t: Dictionary = TsfHands.table(m)[k]
		var xf := TsfHands.grip_xf(m, k, rt)
		var c: Vector3 = TsfHands.posed_fist(m, k)[0]
		print("PROBE ", k, " rifle ", rt, " fist ", c, " axis ", t["fist"]["axis"], " palm_dir ", t["palm_dir"])
		print("PROBE ", k, " grip basis x ", xf.basis.x, " y ", xf.basis.y, " z ", xf.basis.z, " fist at ", xf * c, " offset ", TsfHands.grip_offset(m, rt, k == "l"))
		print("PROBE ", k, " palm_dir in rn ", xf.basis * Vector3(t["palm_dir"][0], t["palm_dir"][1], t["palm_dir"][2]), " axis in rn ", xf.basis * Vector3(t["fist"]["axis"][0], t["fist"]["axis"][1], t["fist"]["axis"][2]))
	if "--knife" in OS.get_cmdline_user_args():
		var km: ArrayMesh = MechV3.knife()[0]
		print("KNIFE aabb ", km.get_aabb(), " sword_scale ", MechV3.sword_scale)
		var fk := TsfHands.posed_fist(m, "r", "knife")
		print("KNIFE fist reach ", fk[2], " radius ", fk[3], " axis ", fk[4])
	if "--tips" in OS.get_cmdline_user_args():
		_tips(m)
	if "--curls" in OS.get_cmdline_user_args():
		_curls(m)
	if "--gunprof" in OS.get_cmdline_user_args():
		_gunprof(rt)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--slice="):  # (--slice=<rifle>:<z>: that gun's cross-section at z, rifle units: its y and x spread)
			var pr := a.substr(8).split(":")
			var mesh: ArrayMesh = WeaponMeshes.mesh(pr[0])
			var z := float(pr[1])
			var lo := Vector3.INF
			var hi := -Vector3.INF
			for sfi in mesh.get_surface_count():  # (the triangles' edges crossing the plane z)
				var arr := mesh.surface_get_arrays(sfi)
				var vv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var ii: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(vv.size()))
				for t in range(0, ii.size(), 3):
					for e in 3:
						var p0 := vv[ii[t + e]]
						var p1 := vv[ii[t + (e + 1) % 3]]
						if (p0.z - z) * (p1.z - z) <= 0.0 and p0.z != p1.z:
							var q := p0.lerp(p1, (z - p0.z) / (p1.z - p0.z))
							lo = lo.min(q)
							hi = hi.max(q)
			print("SLICE %s z %.2f  x %.2f..%.2f  y %.2f..%.2f" % [pr[0], z, lo.x, hi.x, lo.y, hi.y])
	m.free()
	get_tree().quit()


## (--gunprof) The rifle mesh's vertices band by band in y: their z spread, to find where its grip really is.
func _gunprof(rt: String) -> void:
	var mesh: ArrayMesh = WeaponMeshes.mesh(rt)
	print("GUN aabb ", mesh.get_aabb(), " grip ", WeaponMeshes.info(rt, "grip"), " rake ", WeaponMeshes.info(rt, "rake"))
	var vs := PackedVector3Array()
	for s in mesh.get_surface_count():
		vs.append_array(mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX])
	var y := -1.0
	while y < 2.0:
		var zs := {}
		var xm := 0.0
		for v in vs:
			if v.y >= y and v.y < y + 0.1 and v.z > -2.0 and v.z < 2.0:
				zs[snappedf(v.z, 0.1)] = true
				xm = maxf(xm, absf(v.x))
		var k := zs.keys()
		k.sort()
		print("GUN y %.1f xmax %.2f z %s" % [y, xm, str(k)])
		y += 0.1



## (--curls) Each pose's curl as the game poses it: per finger, the signed angle at each joint about its hinge (should read the pose's own).
func _curls(m: MechModel) -> void:
	for k in ["l", "r"]:
		var side: Dictionary = TsfHands.table(m)[k]
		var bones := TsfHands._bones(side)
		for pose in ["rest"] + TsfHands.poses().keys():
			var qs: Array = []
			for b in bones.size():
				qs.append(Quaternion.IDENTITY)
			if pose != "rest":
				qs = TsfHands.pose_quats(m, k, pose)
			var gx: Array = [Basis.IDENTITY]
			for b in range(1, bones.size()):
				gx.append((gx[bones[b][1]] as Basis) * Basis(qs[b] as Quaternion))
			var line := "CURL %s %-6s" % [k, pose]
			var bi := 1
			for fname in ["thumb", "index", "middle", "ring", "pinky"]:
				var fd: Dictionary = side["fingers"][fname]
				var h := TsfHands._v(fd["hinge"]).normalized()
				var prev := TsfHands._v(side["palm_dir"]).normalized()
				var cs := []
				for j in 3:
					var sg: Dictionary = fd["segs"][j]
					var d: Vector3 = (gx[bi + j] as Basis) * (TsfHands._v(sg["tail"]) - TsfHands._v(sg["head"])).normalized()
					var a := (prev - h * prev.dot(h)).normalized()
					var bb := (d - h * d.dot(h)).normalized()
					cs.append(roundi(rad_to_deg(atan2(h.dot(a.cross(bb)), a.dot(bb)))))
					prev = d
				bi += 3
				line += " %s%s" % [fname.substr(0, 2), str(cs)]
			print(line)


## (--tips) Each finger's joints posed, both hands, the left mirrored onto the right (x flipped): where the two hands differ.
func _tips(m: MechModel) -> void:
	for pose in ["rest", "gun", "sword", "open"]:
		var pts := {}
		for k in ["l", "r"]:
			var side: Dictionary = TsfHands.table(m)[k]
			var bones := TsfHands._bones(side)
			var qs: Array = []
			for b in bones.size():
				qs.append(Quaternion.IDENTITY)
			if pose != "rest":
				qs = TsfHands.pose_quats(m, k, pose)
			var gx: Array = [Transform3D.IDENTITY]
			for b in range(1, bones.size()):
				var par: int = bones[b][1]
				gx.append((gx[par] as Transform3D) * Transform3D(Basis(qs[b] as Quaternion), (bones[b][2] as Vector3) - (bones[par][2] as Vector3)))
			var bi := 1
			for fname in ["thumb", "index", "middle", "ring", "pinky"]:
				var fd: Dictionary = side["fingers"][fname]
				var sg: Dictionary = fd["segs"][2]
				var tip: Vector3 = (gx[bi + 2] as Transform3D) * (TsfHands._v(sg["tail"]) - TsfHands._v(sg["head"]))
				if k == "l":
					tip.x = -tip.x
				pts[k + fname] = tip
				bi += 3
		var line := "TIPS %-6s" % pose
		for fname in ["thumb", "index", "middle", "ring", "pinky"]:
			line += " %s r%s l%s d%.2f" % [fname.substr(0, 2), (pts["r" + fname] as Vector3).snappedf(0.01), (pts["l" + fname] as Vector3).snappedf(0.01), (pts["r" + fname] as Vector3).distance_to(pts["l" + fname])]
		print(line)