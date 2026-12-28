extends RefCounted

# Extra clearance in shoulder-local metres for the levelled three-cell
# housing and its top plate. Use a common lift for both sides of each TSF.
const PHENIX_LIFT:={
	"f14":.99, "su57_022":.32, "t94":.36, "t97":.35,
	"su47e":.34, "f16w":.29, "su37m2":.19, "su37ub":.19,
	"su27":.19, "rafale":.18, "f15":.10,
}

var fits:Dictionary
var loaded:=false
var meshes:={}
var materials:={}

func fit(m,k:String)->void:
	var id:=str(m.livery.get("rack",""))
	if id not in ["phenix","pod16","mltms18","aim54cpp","r376m"]:return
	if id=="phenix" and m.get_meta("xb_rack_head",0)!=m.head.get_instance_id():return
	if not loaded:
		loaded=true
		var path:="res://xinba".path_join("NDIV_Research/RibSupports.json")
		var data=JSON.parse_string(FileAccess.get_file_as_string(path))
		if data is Dictionary:fits=data
	if not fits.has(k) or not fits[k].has(id):return
	var pads:Array=m.style_state.get("v3_pads",[])
	for i in mini(2,pads.size()):
		if not is_instance_valid(pads[i]):continue
		var rack=pads[i].get_node_or_null("PauldronRack"+str(i))
		if not is_instance_valid(rack) or not rack.has_node("Missile1"):continue
		var saddle=rack.get_node_or_null("Saddle")
		if not saddle is MeshInstance3D or not saddle.mesh is BoxMesh:continue
		var support:Array=fits[k][id][i]
		var align:=Transform3D.IDENTITY
		if id=="phenix":
			# Roll the entire native launcher around the centre of its contact
			# patch. The calibrated base slope already includes port mirroring.
			var pivot:=Vector3(support[0],support[2],support[1])
			var roll:=Basis(Vector3.BACK,-atan(float(support[3])))
			var lift:float=PHENIX_LIFT.get(k,0.0)
			align=Transform3D(roll,pivot-roll*pivot+Vector3.UP*lift)
			support=support.duplicate()
			# Move only the upper plate and rib tops. The calibrated foot
			# samples at indices 6..16 stay in the original shoulder frame.
			support[2]=pivot.y+lift
			support[3]=0.0
		var key:=k+"/"+id+"/"+str(i)
		if not meshes.has(key):
			var xp=m.get_node_or_null("/root/Xinba/XinbaResearch")
			if xp==null or not is_instance_valid(xp.rack_ui) or not is_instance_valid(xp.rack_ui.pods):continue
			var rows:Array=xp.rack_ui.pods._asset("su37_ribs")
			if rows.is_empty():continue
			meshes[key]=_make(rows,support)
		# The BoxMesh guard above makes this a one-time fit per instance,
		# including cached remounts. Keep lids and sockets in rack space.
		if id=="phenix":rack.transform=rack.transform*align
		saddle.mesh=meshes[key]
		saddle.material_override=null
		saddle.transform=align.inverse() # keep the ribs fixed to the shoulder

func _make(rows:Array,fit_data:Array)->ArrayMesh:
	var mesh:=ArrayMesh.new()
	for row in rows:
		var arrays:Array=row[0].surface_get_arrays(0)
		var pts:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
		var web:bool=row[1] in ["saddle_sides","saddle_center"]
		var mapped:={}
		for j in pts.size():
			var p:=pts[j]
			if mapped.has(p):
				pts[j]=mapped[p]
				continue
			var dx:float=p.x*fit_data[4]
			var top:float=fit_data[2]+fit_data[3]*dx
			if web and p.y<.1:
				var n:=clampi(roundi((p.z+1.27)*3./1.27),0,6)
				var center:=absf(p.x)<.2
				var idx:=(4 if center else (0 if p.x<0. else 7))+int(n/2)
				p.y=fit_data[6+idx]-.10+p.y-(-.076 if center else -.135)
			elif web:p.y=top-.111+p.y-.281
			else:p.y=top+1.4*p.y-.504
			p.x=fit_data[0]+dx
			p.z=fit_data[1]+p.z*fit_data[5]
			mapped[pts[j]]=p
			pts[j]=p
		for j in range(0,pts.size(),3):
			var face:=(pts[j+1]-pts[j]).cross(pts[j+2]-pts[j]).normalized()
			if face.dot(normals[j])<0.:face=-face
			normals[j]=face
			normals[j+1]=face
			normals[j+2]=face
		arrays[Mesh.ARRAY_VERTEX]=pts
		arrays[Mesh.ARRAY_NORMAL]=normals
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		var role:=str(row[2])
		if not materials.has(role):
			var mat:=StandardMaterial3D.new()
			mat.albedo_color=Color.from_string({"frame":"303744","armor":"788898","trim":"4b5668"}.get(role,"4b5668"),Color.DIM_GRAY)
			mat.metallic=.2 if role=="armor" else .55
			mat.roughness=.52
			mat.cull_mode=BaseMaterial3D.CULL_DISABLED
			materials[role]=mat
		mesh.surface_set_material(mesh.get_surface_count()-1,materials[role])
	return mesh
