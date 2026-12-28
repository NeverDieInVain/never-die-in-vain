extends RefCounted
## Cut the actual front display / Type-92 liner along x=0. Independent
## vertices on either bank let the two lips open without stretched faces.
## Work on copies of the arrays only, while the sensor picture breaks up.
var jobs: Array = []
var task := -1
var z := -1.6
var reach := .84
var height := 1.0
var width := 1.8
var opened := false
var classic: MeshInstance3D

func prepare(c: Cockpit) -> void:
	if CockpitLoreWreck.on(c):
		z = -1.24
		reach = .61
		height = .739
		width = 1.01
		for wall: MeshInstance3D in CockpitLoreWreck._walls(c):
			var xf := c.global_transform.affine_inverse()*wall.global_transform
			jobs.append({"node":wall,"xf":xf,"arr":wall.mesh.surface_get_arrays(0)})
	elif not c.panels.is_empty():
		classic = c.panels[0]
		var fine := QuadMesh.new()
		fine.size = (classic.mesh as QuadMesh).size
		fine.subdivide_width = 39
		fine.subdivide_depth = 57
		jobs.append({"node":classic,"xf":classic.transform,"arr":fine.surface_get_arrays(0)})
	if not jobs.is_empty():
		task = WorkerThreadPool.add_task(_split,true,"Black Marrow - split cockpit liner")

func finish() -> void:
	if task!=-1:
		WorkerThreadPool.wait_for_task_completion(task)
		task = -1

func install(death) -> void:
	finish()
	for job: Dictionary in jobs:
		if not job.has("shape"):
			continue
		var mi := job.node as MeshInstance3D
		var mesh := ArrayMesh.new()
		mesh.add_blend_shape(&"tear")
		mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,job.arr,[job.shape])
		mesh.surface_set_material(0,mi.mesh.surface_get_material(0))
		if mi==classic:
			# _rupture has already recorded the original quad for reset.
			if not death._panel_mesh.has(mi):
				death._panel_mesh[mi] = mi.mesh
			death._bend[mi] = [Vector3.ZERO,Vector3.ZERO,0.]
			mi.transform = job.xf
		elif not CockpitLoreWreck._orig.has(mi):
			CockpitLoreWreck._orig[mi] = mi.mesh
		mi.mesh = mesh
		job.erase("arr")
		job.erase("shape")
		job["active"] = true
	opened = true

func move(amount: float) -> void:
	if classic:
		classic.material_override.set_shader_parameter("bulge",0.)
	for job: Dictionary in jobs:
		if job.has("active"):
			(job.node as MeshInstance3D).set_blend_shape_value(0,amount)

# Same bent line for the torn backing, the face itself and every hooked tip.
func edge(s: float, y: float, amount: float) -> Vector3:
	var h := y/height
	var arch := 1.-smoothstep(.27,1.,absf(h))
	var tooth := .039*sin(17.*h)+.026*sin(44.*h)+.019*sin(76.*h+s)
	var run := reach*(.96+.062*sin(8.*h*s)+.04*h*s)
	return Vector3(arch*(s*amount*run+tooth),y,z+amount*arch*(.31+.037*sin(9.*h+s)+.029*sin(26.*h)))

# Split a crossing triangle, interpolating all the imported face attributes.
static func _crossing(arr: Array, a: int, b: int, u: float) -> int:
	var n: int = arr[Mesh.ARRAY_VERTEX].size()
	for slot in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2]:
		if arr[slot]!=null:
			arr[slot].append(arr[slot][a].lerp(arr[slot][b],u))
	if arr[Mesh.ARRAY_TANGENT]!=null:
		for k in 4:
			arr[Mesh.ARRAY_TANGENT].append(arr[Mesh.ARRAY_TANGENT][4*a+k])
	return n

func _split() -> void:
	for job: Dictionary in jobs:
		var arr: Array = job.arr
		var xf: Transform3D = job.xf
		var inv := xf.affine_inverse()
		var src: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		if idx.is_empty():
			continue
		var points := xf*src
		# Keep originals on the right when a vertex lies on the cut.
		var bank := PackedFloat32Array()
		bank.resize(src.size())
		for n in src.size():
			bank[n] = -1. if points[n].x<0. else 1.
		src = PackedVector3Array()
		var out := PackedInt32Array()
		for f in range(0,idx.size(),3):
			var a := idx[f]
			var b := idx[f+1]
			var c := idx[f+2]
			if (bank[a]==bank[b] and bank[a]==bank[c]) or minf(points[a].z,minf(points[b].z,points[c].z))>-.85:
				out.append(a)
				out.append(b)
				out.append(c)
				continue
			for s: float in [-1.,1.]:
				var poly := PackedInt32Array()
				for k in 3:
					var p := idx[f+k]
					var q := idx[f+(k+1)%3]
					if bank[p]==s:
						poly.append(p)
					if bank[p]!=bank[q]:
						var u := points[p].x/(points[p].x-points[q].x)
						poly.append(_crossing(arr,p,q,u))
						bank.append(s)
				for j in range(2,poly.size()):
					out.append(poly[0])
					out.append(poly[j-1])
					out.append(poly[j])
		arr[Mesh.ARRAY_INDEX] = out
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var torn := vs.duplicate()
		for n in vs.size():
			var p := xf*vs[n]
			if p.z>-.86 or absf(p.y)>height:
				continue
			var d := absf(p.x)
			var s := bank[n]
			var fade := smoothstep(.86,1.15,-p.z)
			var k := (1.-smoothstep(.0,width,d))*fade
			var lip := 1.-smoothstep(.0,.145,d)
			var near_edge := edge(s,p.y,0.)
			var far_edge := edge(s,p.y,1.)
			var arch := 1.-smoothstep(.27,1.,absf(p.y/height))
			p.x += near_edge.x*lip*fade
			vs[n] = inv*p
			# Fold sheets back to the sides, with a tighter curl at the cut.
			p.x += (far_edge.x-near_edge.x)*maxf(0.,1.-d/width)*fade
			p.z += k*(far_edge.z-z+.19*arch*sin(PI*minf(1.,d/.42)))
			p.z = lerpf(p.z,far_edge.z,lip*fade*arch)
			torn[n] = inv*p
		arr[Mesh.ARRAY_VERTEX] = vs
		var shape := []
		shape.resize(Mesh.ARRAY_MAX)
		shape[Mesh.ARRAY_VERTEX] = torn
		shape[Mesh.ARRAY_NORMAL] = arr[Mesh.ARRAY_NORMAL]
		shape[Mesh.ARRAY_TANGENT] = arr[Mesh.ARRAY_TANGENT]
		job["shape"] = shape
