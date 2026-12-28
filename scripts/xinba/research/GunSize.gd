extends RefCounted
## Lengths before the stock 0.62 world conversion. Keep the receiver and
## wrist reference fixed. Most of a support gun's extra reach is forward.
const LENGTHS:={"type82":11.59,"gws9":11.59,"a97":11.59,"a97m2b":14.8,"j11ac":11.59,"j36ac":11.59,
	"mk57":28.4,"jf120":26.5,"rail99":28.4}
var scenes: Array=[]
var grip:Vector3
var width:float
var back:float
var front:float
func _point(v:Vector3)->Vector3:
	var d=v-grip
	return grip+Vector3(d.x*width,d.y*width,d.z*(front if d.z<0. else back))
func _build(source:ArrayMesh,tr:Transform3D)->ArrayMesh:
	var out:=ArrayMesh.new()
	var inv:=tr.affine_inverse()
	for i in source.get_surface_count():
		var a:=source.surface_get_arrays(i)
		var verts:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
		var normals=a[Mesh.ARRAY_NORMAL]
		for j in verts.size():
			var v:=tr*verts[j]
			verts[j]=inv*_point(v)
			if normals!=null:
				var normal:Vector3=tr.basis*normals[j]
				normal.z*=width/(front if v.z<grip.z else back)
				normals[j]=(inv.basis*normal).normalized()
		a[Mesh.ARRAY_VERTEX]=verts
		a[Mesh.ARRAY_NORMAL]=normals
		out.add_surface_from_arrays(source.surface_get_primitive_type(i),a)
		out.surface_set_material(i,source.surface_get_material(i))
		out.surface_set_name(i,source.surface_get_name(i))
	return out
func install(registry,available:Dictionary)->void:
	if available.has("amws21"):
		_black_amws(registry.gun("amws21"))
	for id in LENGTHS:
		if not available.has(id):continue
		var item:Dictionary=registry.gun(id)
		var scene:PackedScene=load(item.model)
		if not scene or scene.has_meta("_xb330"):continue
		var node:=scene.instantiate()
		var list=node.find_children("*","MeshInstance3D",true,false)
		if list.size()!=1 or not list[0].mesh is ArrayMesh:
			node.free()
			continue
		var mi:MeshInstance3D=list[0]
		var tr:=mi.transform
		var parent=mi.get_parent()
		while parent!=node and parent is Node3D:
			tr=parent.transform*tr
			parent=parent.get_parent()
		var box:AABB=tr*mi.get_aabb()
		var pts:Dictionary=item.points
		grip=pts.grip
		var ratio:float=float(LENGTHS[id])/box.size.z
		width=minf(1.32,ratio)
		back=minf(1.22,ratio)
		front=(float(LENGTHS[id])-back*(box.end.z-grip.z))/(grip.z-box.position.z)
		if id=="a97m2b":
			# A-97's 11.59 m body compared with a 97M2B of the same
			# overall length, including its blade. Bring the receiver,
			# not the point of the blade, up to the same scale.
			width=1.42
			front=ratio
			back=ratio
		mi.mesh=_build(mi.mesh,tr)
		var size:Vector3=(tr*mi.get_aabb()).size
		if scene.pack(node)!=OK:
			node.free()
			continue
		node.free()
		scene.set_meta("_xb330",true)
		scenes.append(scene)
		# Auxiliary-hand IK chooses a reachable point along the longer fore-end.
		for k in ["muzzle","muzzle2","port","mag","two_butt"]:
			if pts.get(k) is Vector3 and pts[k]!=Vector3.ZERO:pts[k]=_point(pts[k])
		if pts.get("mag_size") is Vector3:pts.mag_size*=Vector3(width,width,back)
		for k in ["two_support","two_palm"]:
			if pts.get(k) is Vector3:pts[k]=grip+(pts[k]-grip)*Vector3(width,width,1.07)
		var h:Dictionary=item.get("heat",{})
		if h.has("barrel_z"):
			for i in 2:h.barrel_z[i]=_point(Vector3(0,0,h.barrel_z[i])).z
		if h.has("bore_y"):h.bore_y=_point(Vector3(0,h.bore_y,0)).y
		if h.has("bore_r"):h.bore_r*=width
		# Align the index finger with the raised trigger after remapping
		# both bores and the magazine in the original local frame.
		if id=="a97m2b":pts.grip+=Vector3(0,0.74,-0.15)
		print("Xinba size ",id," ",box.size.z," -> ",size.z," muzzle ",pts.muzzle)

# Apply the finish to the equipment scene at registration, before NDIV
# creates its barrel heat shader, so each hand and rack samples the same
# skin. Never alter the source texture or the AMWS-21S support cannon.
func _black_amws(item:Dictionary)->void:
	var path:String=item.get("model","")
	if path!="res://assets/tsf/v3/v3_amws21h.glb":return
	var scene:PackedScene=load(path)
	if not scene or scene.has_meta("_xb_amws_finish"):return
	var root:=scene.instantiate()
	var changed:=false
	for mi in root.find_children("*","MeshInstance3D",true,false):
		if not mi.mesh is ArrayMesh or mi.mesh.get_surface_count()!=1:continue
		var original=mi.mesh.surface_get_material(0)
		if not original is BaseMaterial3D or not original.albedo_texture:continue
		var src:Image=original.albedo_texture.get_image()
		if not src or src.get_size()!=Vector2i(1024,1024):continue
		if src.is_compressed() and src.decompress()!=OK:continue
		src.clear_mipmaps()
		var black:Image=src.duplicate()
		black.adjust_bcs(0.78,1.0,0.045)
		# Keep the sight and receiver badges legible against graphite.
		for rect in [Rect2i(65,133,27,39),Rect2i(380,174,28,51),Rect2i(428,175,25,45),Rect2i(519,140,25,43),Rect2i(699,132,25,39),Rect2i(975,308,13,27),Rect2i(690,555,33,82),Rect2i(623,731,13,25),Rect2i(681,775,35,81),Rect2i(853,638,28,36)]:
			black.blit_rect(src,rect,rect.position)
		black.generate_mipmaps()
		var mat:BaseMaterial3D=original.duplicate()
		mat.albedo_texture=ImageTexture.create_from_image(black)
		mi.mesh=mi.mesh.duplicate()
		mi.mesh.surface_set_material(0,mat)
		changed=true
	if changed and scene.pack(root)==OK:
		scene.set_meta("_xb_amws_finish",true)
		scenes.append(scene)
	root.free()
