extends RefCounted
const Cradle=preload("res://scripts/xinba/research/F14Cradle.gd")

# Shoulder-space metres, measured against both pads with closed/open lids.
# X is the deviation from the calibrated rib top. Y shortens the centre
# adapter without scaling the case, hinges or the three live missiles.
const PHENIX_FIT:={
	"ef2000":Vector2(-.22,0), "f14":Vector2(.92,.74), "f15":Vector2(.10,0),
	"f15actv":Vector2(-.25,.08), "f15e":Vector2(-.21,0), "f15us":Vector2(-.22,0),
	"f16w":Vector2(.29,0), "f18e":Vector2(-.81,.08), "f22a":Vector2(-.24,0),
	"f47":Vector2(-.36,.09), "fc31":Vector2(-.36,0), "fck1":Vector2(-.43,.03),
	"j10":Vector2(-.36,0), "j10b":Vector2(-.08,0), "j10x":Vector2(-.25,0),
	"j11":Vector2(-.36,0), "j16od":Vector2(-.43,.08), "j20":Vector2(-.37,.16),
	"j36":Vector2(-.36,.15), "j8":Vector2(-.38,.08), "j8f":Vector2(-.28,0),
	"j9":Vector2(-.15,0), "jf17":Vector2(-.20,0), "lavi":Vector2(-.25,0),
	"mig29":Vector2(-.11,.74), "mig29ovt":Vector2.ZERO, "rafale":Vector2(.18,0),
	"su27":Vector2(.19,0), "su37m2":Vector2(.19,0), "su37ub":Vector2(.19,0),
	"su47e":Vector2(.34,0), "su57_022":Vector2(.32,.32), "t94":Vector2(.36,0),
	"t941c":Vector2(-.42,.01), "t97":Vector2(.35,0), "type00a":Vector2(-.42,.24),
	"type00f":Vector2(-.42,.24), "xfj01":Vector2(-.37,0), "yf23":Vector2(-.43,.36),
}

var fits:Dictionary
var loaded:=false
var meshes:={}
var materials:={}
var adapters:={}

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
		if k=="f14" and id=="phenix":
			var app=m.get_node_or_null("/root/Xinba/XinbaResearch")
			if app and is_instance_valid(app.rack_ui) and is_instance_valid(app.rack_ui.pods):
				if Cradle.fit(rack,saddle,i,app.rack_ui.pods):continue
		var support:Array=fits[k][id][i]
		var align:=Transform3D.IDENTITY
		var key:=k+"/"+id+"/"+str(i)
		var inset:=0.
		if id=="phenix":
			# Roll the entire native launcher around the centre of its contact
			# patch. The calibrated base slope already includes port mirroring.
			var pivot:=Vector3(support[0],support[2],support[1])
			var roll:=Basis(Vector3.BACK,-atan(float(support[3])))
			var adjustment:Vector2=PHENIX_FIT.get(k,Vector2.ZERO)
			var lift:=adjustment.x
			inset=adjustment.y
			align=Transform3D(roll,pivot-roll*pivot+Vector3.UP*lift)
			support=support.duplicate()
			# Move only the upper plate and rib tops. The calibrated foot
			# samples at indices 6..16 stay in the original shoulder frame.
			support[2]=pivot.y+lift
			support[3]=0.0
		if not meshes.has(key):
			var xp=m.get_node_or_null("/root/Xinba/XinbaResearch")
			if xp==null or not is_instance_valid(xp.rack_ui) or not is_instance_valid(xp.rack_ui.pods):continue
			var rows:Array=xp.rack_ui.pods._asset("su37_ribs")
			if rows.is_empty():continue
			meshes[key]=_make(rows,support)
		# The BoxMesh guard above makes this a one-time fit per instance,
		# including cached remounts. Keep lids and sockets in rack space.
		if id=="phenix":
			if inset>0. and _shorten_adapter(rack,key,align,support[2],inset):
				align.origin.y-=inset
			rack.transform=rack.transform*align
		saddle.mesh=meshes[key]
		saddle.material_override=null
		saddle.transform=align.inverse() # keep the ribs fixed to the shoulder

func _shorten_adapter(rack:Node3D,key:String,pose:Transform3D,seat:float,inset:float)->bool:
	var frame:=rack.get_node_or_null("phenix_frame") as MeshInstance3D
	if frame==null or not frame.mesh is ArrayMesh or frame.mesh.get_surface_count()!=1:return false
	if not adapters.has(key):
		var xf:=pose*frame.transform
		var arr:=frame.mesh.surface_get_arrays(0)
		var pts:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
		var normals:PackedVector3Array=arr[Mesh.ARRAY_NORMAL]
		# The first 28 triangles are the solid adapter on both mirrored
		# frames. Reject any other layout instead of bending a tube or lid.
		if pts.size()!=2364 or normals.size()!=pts.size() or arr[Mesh.ARRAY_INDEX]!=null:return false
		var foot_corners:=0
		var shift:=xf.basis.inverse()*(Vector3.UP*inset)
		for j in 84:
			var p:=xf*pts[j]
			if absf(p.z)>.86 or absf(p.x)>.88:return false
			if absf(p.y-seat)<.001:
				foot_corners+=1
				pts[j]+=shift
			elif p.y-seat<.9:return false
		if foot_corners!=38:return false
		for j in range(0,84,3):
			var face:=(pts[j+1]-pts[j]).cross(pts[j+2]-pts[j]).normalized()
			if face.dot(normals[j])<0.:face=-face
			for corner in 3:normals[j+corner]=face
		arr[Mesh.ARRAY_VERTEX]=pts
		arr[Mesh.ARRAY_NORMAL]=normals
		var piece:=ArrayMesh.new()
		piece.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
		piece.surface_set_material(0,frame.mesh.surface_get_material(0))
		adapters[key]=piece
	frame.mesh=adapters[key]
	return true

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
