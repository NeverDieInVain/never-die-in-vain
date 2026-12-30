extends RefCounted
## Advanced paint for local Workshop airframes. Keep slot selection, hit testing,
## mirroring and brush topology from NDIV. Don't merge different TSFs into F-4.
const PAINT=preload("res://scripts/tsf_paint.gd")
const PATH:="user://Xinba_PartPaint_400.cfg"
const META:=&"_xb_part_paint_345"
var cfg:=ConfigFile.new()
var native_models:bool=load("res://scripts/tsf_paint.gd").has_method("own_split")

func local_only(k:String)->bool:
	return k=="bmpt" or not native_models

var version:={}
var models:={}

func _init():
	if FileAccess.file_exists(PATH):cfg.load(PATH)

func tick(xp,ed):
	if not is_instance_valid(ed) or not is_instance_valid(ed.get("mech")) or not is_instance_valid(ed.get("adv")):return
	if not ed.adv is Workshop:
		if ed.adv.get_script().resource_path!="res://scripts/paint_editor.gd":return
		var brush=Workshop.new(ed)
		brush.owner_paint=self
		if ed.tree_exiting.is_connected(ed.adv.leave):ed.tree_exiting.disconnect(ed.adv.leave)
		ed.adv=brush
		ed.tree_exiting.connect(brush.leave)
		if ed.tab=="advanced":ed._show_tab("advanced")
	apply_model(xp,ed.mech)

func data(k:String)->Dictionary:
	if not models.has(k):
		var record=cfg.get_value("hulls",k,{})
		if not record is Dictionary:record={}
		models[k]=record
	return models[k]

func store(k:String,v:Dictionary):
	models[k]=v.duplicate(true)
	version[k]=int(version.get(k,0))+1
	cfg.set_value("hulls",k,models[k])
	if cfg.save(PATH)!=OK:push_warning("Unable to save Workshop paint locally")

func clear_overrides(k:String)->bool:
	if not local_only(k):return true
	if cfg.has_section_key("hulls",k):
		var old=cfg.get_value("hulls",k)
		cfg.erase_section_key("hulls",k)
		if cfg.save(PATH)!=OK:
			cfg.set_value("hulls",k,old)
			return false
	models.erase(k)
	version[k]=int(version.get(k,0))+1
	return true

func _restore(m):
	if not m.has_meta(META):return
	for row in m.get_meta(META).changes:
		var mi=row[0].get_ref()
		if is_instance_valid(mi):
			if mi.mesh==row[2]:mi.mesh=row[1]
			if row.size()>4 and mi.material_override==row[4]:mi.material_override=row[3]
	m.remove_meta(META)

func _find(m,key:String):
	var target=m.style_state.get("v3_dest",{}).get(key)
	var src=m.style_state.get("v3_parts",{}).get(key)
	if src is MeshInstance3D:src=src.mesh
	if not target is Array or not is_instance_valid(target[0]) or not src is Mesh:return null
	var box:AABB=src.get_aabb()
	for child in target[0].get_children():
		if not child is MeshInstance3D or not child.mesh is ArrayMesh:continue
		var actual:AABB=child.mesh.get_aabb()
		if box.position.distance_squared_to(actual.position)<.000016 and box.size.distance_squared_to(actual.size)<.000016:return child
	return null

func _paint_part(m,id:String,part:String,rows:Array,colors:Array,changes:Array):
	var mi=_find(m,part)
	if not mi:return
	var old=m.style
	m.style=id
	m.custom=""
	var g:Dictionary=PAINT.seg(m,part)
	m.custom=id
	m.style=old
	var base:ArrayMesh=mi.mesh
	if g.is_empty() or base.get_surface_count()!=1 or g.n*3!=base.get_faces().size():return
	# Mirror NDIV's restrictions even for paint saved by older versions.
	# Retain the saved list but never paint over sensors or intakes.
	var st:=SurfaceTool.new()
	st.create_from(base,0)
	st.deindex()
	var arrays:=st.commit_to_arrays()
	var uv=arrays[Mesh.ARRAY_TEX_UV]
	var c=arrays[Mesh.ARRAY_COLOR]
	if not c is PackedColorArray or c.size()!=3*g.n:return
	var atlas:=base.resource_name.begins_with("Phase3_")
	for row in rows:
		var t:=int(row.get("tri",-1))
		if t<0 or t>=g.n or g.roles[t]==255:continue
		var col:Color=colors[row.c]
		if atlas:col=col.srgb_to_linear()
		for face in PAINT.area(g,t,row.z):
			for j in 3:
				var v:int=face*3+j
				# The atlas shader treats negative UV.x as untextured inserts.
				if atlas:uv[v].x=-2.
				c[v]=Color(col,c[v].a)
	arrays[Mesh.ARRAY_TEX_UV]=uv
	arrays[Mesh.ARRAY_COLOR]=c
	var result=ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],{},base.surface_get_format(0)&~Mesh.ARRAY_FORMAT_INDEX)
	if result.get_surface_count()!=1:return
	result.resource_name=base.resource_name
	result.surface_set_material(0,base.surface_get_material(0))
	changes.append([weakref(mi),base,result])
	mi.mesh=result

func _paint_vehicle(m,k:String,list:Array,colors:Array,changes:Array):
	var body=m.get_node_or_null("BMPTBody")
	if not body:return
	for row in list:
		var i=int(row.p.trim_prefix("hull"))
		if i<0 or i>=body.get_child_count():continue
		var mi=body.get_child(i)
		if not mi is MeshInstance3D or not mi.mesh or mi.mesh.get_surface_count()==0:continue
		var mat=mi.get_active_material(0)
		if not mat is BaseMaterial3D:continue
		var own=mat.duplicate()
		own.albedo_color=colors[row.c]
		changes.append([weakref(mi),mi.mesh,mi.mesh,mi.material_override,own])
		mi.material_override=own

func apply_model(_xp,m):
	if not is_instance_valid(m) or not m.is_node_ready() or not is_instance_valid(m.get("head")):return
	var k:String=m.custom
	if k=="":return
	if not local_only(k):
		_restore(m)
		return
	var record:=data(k)
	var list=record.get("areas",[])
	if not list is Array or list.is_empty():
		_restore(m)
		return
	var mark:=str(k,"/",m.head.get_instance_id(),"/",version.get(k,0))
	if m.has_meta(META):
		var prev=m.get_meta(META)
		if prev.mark==mark:
			var changed=false
			for item in prev.changes:
				var part=item[0].get_ref()
				if not is_instance_valid(part) or part.mesh!=item[2]:
					changed=true
					break
			if not changed:return
		_restore(m)
	var changes:=[]
	var look:Dictionary=m.livery.duplicate()
	look.merge(record.get("colors",{}),true)
	var colors:=[]
	for i in 8:colors.append(PAINT.slot_col(look,i))
	var groups:={}
	for row in list:
		if not row is Dictionary or not row.get("p") is String or not row.get("c") is int or not row.c in range(8):continue
		if row.get("z") not in ["part","face","plate"]:continue
		if k=="bmpt" and not row.p.begins_with("hull"):continue
		if not groups.has(row.p):groups[row.p]=[]
		groups[row.p].append(row)
	if k=="bmpt":
		var clean:=[]
		for row in groups.values():clean.append(row.back())
		_paint_vehicle(m,k,clean,colors,changes)
	else:
		for part in groups:_paint_part(m,k,part,groups[part],colors,changes)
	if not changes.is_empty():m.set_meta(META,{"mark":mark,"changes":changes})

class Workshop:
	extends "res://scripts/paint_editor.gd"
	var owner_paint
	var _stack:={}
	var _swing:={}
	var _vehicle_mesh:={}
	var _vehicle_hover
	var _shade
	var _prev_size:=""
	var _building:=""

	func _init(e:LoadoutEditor):
		super(e)

	func forget_paint(k:String):
		_stack.erase(k)
		_swing.erase(k)

	func _mod()->String:
		if _building!="":return _building
		if not owner_paint or not is_instance_valid(E.mech):return ""
		return E.mech.custom if owner_paint.local_only(E.mech.custom) else ""

	func active()->bool:
		if _mod()!="":return E.tab=="advanced"
		return super.active()

	func _list()->Array:
		var k:=_mod()
		if k=="":return super._list()
		return owner_paint.data(k).get("areas",[])

	func _look()->Dictionary:
		var k:=_mod()
		if k=="":return super._look()
		var look:Dictionary=E.liv.duplicate()
		look.merge(owner_paint.data(k).get("colors",{}),true)
		return look

	func _remember(what:String="")->void:
		var k:=_mod()
		if k=="":
			super._remember(what)
			return
		if not _stack.has(k):_stack[k]=[]
		var history:Array=_stack[k]
		if what!="colour" or _swing.get(k,"")!=what:
			history.append(owner_paint.data(k).duplicate(true))
			if history.size()>35:history.pop_front()
		_swing[k]=what

	func _write(list:Array)->void:
		var k:=_mod()
		if k=="":
			super._write(list)
			return
		var info:Dictionary=owner_paint.data(k).duplicate(true)
		info.areas=list.duplicate(true)
		owner_paint.store(k,info)
		_put()

	func _put()->void:
		if _mod()=="":
			super._put()
			return
		owner_paint.apply_model(null,E.mech)

	func undo()->void:
		var k:=_mod()
		if k=="":
			super.undo()
			return
		if _stack.get(k,[]).is_empty():return
		_swing[k]=""
		owner_paint.store(k,_stack[k].pop_back())
		_put()
		_show()

	func clear_all()->void:
		if _mod()=="":
			super.clear_all()
			return
		if _list().is_empty():return
		_remember()
		_write([])
		_show()

	func _colour(c:Color)->void:
		var k:=_mod()
		if k=="":
			super._colour(c)
			return
		_remember("colour")
		var info:Dictionary=owner_paint.data(k).duplicate(true)
		var chosen:Dictionary=info.get("colors",{})
		var html="#"+c.to_html(false)
		if slot<3:
			chosen[["main","trim","accent"][slot]]=html
		else:
			var arr:=[]
			var look=_look()
			for i in range(3,8):arr.append("#"+TsfPaint.slot_col(look,i).to_html(false))
			arr[slot-3]=html
			chosen.palette=arr
		info.colors=chosen
		owner_paint.store(k,info)
		_put()
		_show(false)

	func _show(picker:bool=true)->void:
		if _mod()=="":
			super._show(picker)
			return
		var real=E.liv
		E.liv=_look()
		super._show(picker)
		E.liv=real
		_sync_tools()

	func _sync_tools()->void:
		if not is_instance_valid(_tools):return
		var k:=_mod()
		if k=="":return
		for b in _tools.find_children("*","Button",true,false):
			for conn in b.pressed.get_connections():
				var cmd=conn.callable.get_method()
				if cmd=="undo":
					b.disabled=_stack.get(k,[]).is_empty()
					b.modulate.a=.4 if b.disabled else 1.
				if k=="bmpt" and cmd in ["set_size","toggle_both"]:b.hide()

	func _keep(t:String)->void:
		if _mod()=="":
			super._keep(t)
			return
		var old=E.liv
		E.liv=_look()
		super._keep(t)
		E.liv=old

	func _ray(p:Vector2)->Dictionary:
		var k:=_mod()
		if k=="":return super._ray(p)
		if k=="bmpt":return _vehicle_ray(p)
		var m=E.mech
		var st=m.style
		m.custom=""
		m.style=k
		var hit=super._ray(p)
		m.style=st
		m.custom=k
		return hit

	func _brushed(list:Array,part:String,tri:int)->Array:
		var k:=_mod()
		if k=="":return super._brushed(list,part,tri)
		if k=="bmpt":
			var items=list.filter(func(r):return r.p!=part)
			if not erase:items.append({"p":part,"z":"part","c":slot,"k":"lt","at":[0.,0.,0.]})
			return items
		var m=E.mech
		var st=m.style
		m.custom=""
		m.style=k
		var result=list.duplicate(true)
		var hits=[[part,tri]]
		if both:
			var mirror=TsfPaint.across(m,part,tri,size)
			if not mirror.is_empty():hits.append(mirror)
		for target in hits:
			var g=TsfPaint.seg(m,target[0])
			if g.is_empty() or target[1]<0 or target[1]>=g.n:continue
			if g.roles[target[1]]==255:continue
			var faces=TsfPaint.area(g,target[1],size)
			if faces.is_empty():continue
			var key:int=faces[0]
			var i=result.size()-1
			while i>=0:
				var r=result[i]
				if r.p==target[0] and (r.z==size and r.get("tri")==key or erase and faces.has(r.get("tri",-1))):
					result.remove_at(i)
				i-=1
			if not erase:result.append({"p":target[0],"tri":key,"z":size,"c":slot})
		m.style=st
		m.custom=k
		return result

	func _click(p:Vector2)->void:
		if _mod()=="":
			super._click(p)
			return
		var hit=_ray(p)
		if hit.is_empty():return
		if not hit.has("tri"):
			E._say_note("PAINT GOES ON THE TSF, NOT ITS WEAPONS OR HANDS")
			return
		if _mod()!="bmpt" and int(hit.get("role",255))==255:
			E._say_note("LIGHTS AND INTAKES DON'T TAKE PAINT")
			return
		var result=_brushed(_list().duplicate(true),hit.part,hit.tri)
		if result==_list() or result.size()>120:return
		_remember()
		_write(result)
		_show()

	func _pick_up(p:Vector2)->void:
		var k:=_mod()
		if k=="":
			super._pick_up(p)
			return
		var hit=_ray(p)
		if not hit.has("tri"):return
		if k=="bmpt":
			for r in _list():
				if r.p==hit.part:take(r.c)
			return
		if int(hit.get("role",255))==255:return
		var m=E.mech
		var st=m.style
		m.custom=""
		m.style=k
		var top=-1
		var g=TsfPaint.seg(m,hit.part)
		var strokes=owner_paint.data(k).get("areas",[])
		for idx in range(strokes.size()-1,-1,-1):
			var row=strokes[idx]
			if row.p!=hit.part or row.tri>=g.n:continue
			if TsfPaint.area(g,row.tri,row.z).has(hit.tri):
				top=row.c
				break
		if top<0 and hit.role!=255:top=TsfPaint.own_slot(m,hit.part,hit.role)
		m.style=st
		m.custom=k
		if top in range(8):take(top)

	func _mark(part:String,tri:int)->void:
		var k:=_mod()
		if k=="":
			super._mark(part,tri)
			return
		if k=="bmpt":
			_vehicle_mark(part)
			return
		var m=E.mech
		var st=m.style
		m.custom=""
		m.style=k
		super._mark(part,tri)
		m.style=st
		m.custom=k

	func _clear_marks()->void:
		if is_instance_valid(_vehicle_hover) and _vehicle_hover.material_overlay==_shade:_vehicle_hover.material_overlay=null
		_vehicle_hover=null
		super._clear_marks()

	func build_tab(left:VBoxContainer,right:VBoxContainer)->void:
		var k:=_mod()
		if not _prev_size.is_empty() and k!="bmpt":
			size=_prev_size
			_prev_size=""
		if k=="bmpt" and _prev_size.is_empty():
			_prev_size=size
			size="part"
		if k=="":
			super.build_tab(left,right)
			return
		var m=E.mech
		var st=m.style
		_building=k
		m.custom=""
		m.style=k
		var real=E.liv
		E.liv=_look()
		super.build_tab(left,right)
		E.liv=real
		m.style=st
		m.custom=k
		_building=""
		_sync_tools()

	func _vehicle_ray(p:Vector2)->Dictionary:
		var body=E.mech.get_node_or_null("BMPTBody")
		if not body:return {}
		var a:Vector3=E._cam.project_ray_origin(p)
		var dir:Vector3=E._cam.project_ray_normal(p)
		var hit:={}
		var near:=INF
		for i in body.get_child_count():
			var mi=body.get_child(i)
			# Missile sockets are also children of the rigid hull. They have
			# no surface and must never become part of its paint selection.
			if not mi is MeshInstance3D or not mi.mesh or not mi.is_visible_in_tree():continue
			if not _vehicle_mesh.has(i):
				var faces:PackedVector3Array=mi.mesh.get_faces()
				if faces.is_empty() or faces.size()%3:continue
				var tri:=TriangleMesh.new()
				tri.create_from_faces(faces)
				_vehicle_mesh[i]=tri
			var at=_vehicle_mesh[i].intersect_ray(mi.to_local(a),mi.global_basis.inverse()*dir)
			if not at is Dictionary or at.is_empty():continue
			var dist:float=mi.to_global(at.position).distance_squared_to(a)
			if dist<near:
				near=dist
				hit={"part":"hull"+str(i),"tri":0,"at":at.position,"role":0}
		return hit

	func _vehicle_mark(part:String):
		var body=E.mech.get_node_or_null("BMPTBody")
		if not body or not part.begins_with("hull"):return
		_clear_marks()
		var i=part.trim_prefix("hull").to_int()
		if i>=body.get_child_count() or not body.get_child(i) is MeshInstance3D:return
		if not _shade:
			_shade=StandardMaterial3D.new()
			_shade.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
			_shade.albedo_color=Color(1.,.65,.12,.34)
			_shade.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		_vehicle_hover=body.get_child(i)
		_vehicle_hover.material_overlay=_shade

