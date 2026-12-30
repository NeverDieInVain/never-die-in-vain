extends RefCounted
const Cradle=preload("res://scripts/xinba/research/F14Cradle.gd")
const FILE:="user://Xinba_Pods_400.cfg"
# Research order is independent of Coop.RACK_IDS, which is fixed on the wire.
const IDS:=["pod16","mltms18","phenix","aim54cpp","r376m"]
const RESEARCH:={
	"pod16":{
		"zh":"92 式 16 管","en":"Type 92 · 16-cell","price":1300,"code":"TYPE 92",
		"short":"近程连射","short_en":"Rapid fire",
		"role":"轻型导弹箱 · 近程压制","role_en":"Light pod · Short-range support",
		"line":"每锁 0.2 秒，发射间隔 0.3 秒。","line_en":"Lock in 0.2 s. Salvo gap 0.3 s.",
		"trait":"锁定圈 10°，光线级优先。","trait_en":"10° cone, Laser-class first."
	},
	"mltms18":{
		"zh":"MLTMS-18","en":"MLTMS-18","price":1850,"code":"MLTMS-18",
		"short":"大容量","short_en":"High cap.",
		"role":"轻型导弹箱 · 持续压制","role_en":"Light pod · Sustained fire",
		"line":"单侧备弹 18 枚，最多锁定 6 个目标。","line_en":"18 missiles per side, up to 6 locks.",
		"trait":"比 92 式飞得更快，爆炸半径略小。","trait_en":"Faster than the Type 92, with a smaller blast."
	},
	"phenix":{
		"zh":"Phenix 三联装","en":"Phenix Triple","price":2400,"code":"PHENIX",
		"short":"子母弹","short_en":"Cluster",
		"role":"重型导弹箱 · 远程覆盖","role_en":"Heavy pod · Area saturation",
		"line":"左右各 5°，最远 3000 米。","line_en":"±5° search within 3,000 m.",
		"trait":"飞行中分裂成 12 枚子弹体，每枚 75 伤害。","trait_en":"Splits in flight into 12 bomblets, each dealing 75 damage."
	},
	"aim54cpp":{
		"zh":"AIM-54CPP 四联装","en":"AIM-54CPP Quad","price":2950,"code":"AIM-54CPP",
		"short":"高速突击","short_en":"High speed",
		"role":"AIM-54CPP 四联装重型导弹箱","role_en":"AIM-54CPP · 4-cell heavy missile pod"
	},
	"r376m":{
		"zh":"R-376M","en":"R-376M","price":3500,"code":"R-376M",
		"short":"重型六联","short_en":"Six-cell",
		"role":"R-376M 六联装重型导弹箱","role_en":"R-376M · 6-cell heavy missile pod"
	}
}
const LENGTH:={"phenix":7.55,"aim54cpp":6.75,"pod16":8.35,"mltms18":7.55,"r376m":7.2}
const SOCKET:={"phenix":Vector3(-.060,-.143,.058),"aim54cpp":Vector3(0,-.240,.031),"pod16":Vector3(0,-.120,.02),"mltms18":Vector3(0,-.178,.034),"r376m":Vector3(0,-.24617,0)}
const SIDE:=["l","r"]
const NODE:=["XBPod_L","XBPod_R"]
var cfg:=ConfigFile.new()
var models:={}
var mounts:={}
var host
var scene_id:=0
var opened:=[false,false]
var active:=[false,false]
var gens:={}
var flip:=false
var missiles

func _init(pilot):
	host=pilot
	missiles=load("res://scripts/xinba/research/Missiles.gd").new(host)
	var path:String=host.root_dir.path_join("PodMounts.json")
	if FileAccess.file_exists(path):
		var loaded:Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
		if loaded is Dictionary:mounts=loaded
	pod_faces=JSON.parse_string(FileAccess.get_file_as_string(host.root_dir.path_join("PodSupports.json")))
	_register_research()

func _register_research()->void:
	# Share the weapon ledger and SL transactions, never the hand-gun registry.
	var folder:String=host.root_dir.path_join("Pods")
	var ready:=not mounts.is_empty() and FileAccess.file_exists(folder.path_join("su37_ribs.json"))
	var previous:=""
	for row in IDS.size():
		var id:String=IDS[row]
		var spec:Array=missiles.SPECS[id]
		var count:int=spec[0]
		var d:Dictionary=RESEARCH[id].duplicate()
		if id in ["aim54cpp","r376m"]:
			# The card describes the equipped pair. The rack label still counts one side.
			var loadout:=[2*count,int(spec[3])]
			var ranges:=[str(float(spec[4])/1000.0).trim_suffix(".0"),str(spec[1]).trim_suffix(".0")]
			d.line="双肩共 %d 枚  ·  最高弹速 %d 米/秒"%loadout
			d.line_en="%d missiles across both shoulders  ·  Top speed %d m/s"%loadout
			d.trait="最大锁距 %s 公里  ·  爆炸半径 %s 米"%ranges
			d.trait_en="Lock range %s km  ·  Blast radius %s m"%ranges
		d.merge({"pod":true,"col":3,"row":row,"parent":previous,"starter":false,
			"dual":false,"two":false,"speed_factor":0.9,"stats":{},"label":"× %d"%count,
			"native":false,"sha":"","dps":0.0})
		host.account.gun_defs[id]=d
		var points:Array=missiles.round_model.data.get(id,{}).get("points",[])
		if ready and points.size()==count and FileAccess.file_exists(folder.path_join(id+".json")):
			host.account.gun_installed[id]=true
		previous=id

func label(id:String)->String:
	if id=="r77":return "R-77"
	if id=="bmpt54":return "AIM-54CPP"
	return RESEARCH[id].en if host.account.data.en else RESEARCH[id].zh
func can_equip(k:String,id:String)->bool:
	return k not in ["su30t4","t94p3"] and id in IDS and mounts.has(k) and host.account.gun_installed.has(id) and not host.account.gun_locked(id)
func get_slot(k:String,i:int)->String:
	if i not in [0,1]:return ""
	var id=cfg.get_value(k,SIDE[i],"")
	return id if id is String and can_equip(k,id) else ""
static func payload(picks:Array,mask:int)->Array:
	if mask==0:return picks
	return ["phenix" if mask&1 else picks[0],"phenix" if mask&2 else picks[1]]

func raised(k:String,i:int)->bool:
	return cfg.get_value(k,"open_"+SIDE[i],false)==true
func choose(k:String,i:int,id:String)->bool:
	if k=="su30t4" or i not in [0,1]:return false
	if not mounts.has(k):return id==""
	if id!="" and not can_equip(k,id):return false
	if k=="f14" and id!="" and (id=="phenix" or host.quad.get_slot(i,k)=="phenix"):return false
	# Dormant pre-research fits stay saved until unlocked or explicitly replaced.
	var prior:Variant=cfg.get_value(k,SIDE[i],"")
	if id==prior:return true
	cfg.set_value(k,SIDE[i],id)
	if cfg.save(FILE)==OK:return true
	cfg.set_value(k,SIDE[i],prior)
	return false
func toggle(k:String,i:int):
	cfg.set_value(k,"open_"+SIDE[i],not raised(k,i))
	if cfg.save(FILE)!=OK:cfg.set_value(k,"open_"+SIDE[i],not raised(k,i))
func _asset(id:String)->Array:
	if models.has(id):return models[id]
	var dst:=[]
	var path:="res://xinba".path_join("NDIV_Research/Pods/"+id+".json")
	var rows=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not rows is Array:return []
	for row in rows:
		var pos:=Marshalls.base64_to_raw(row.v).to_float32_array()
		var normal:=Marshalls.base64_to_raw(row.norm).to_float32_array()
		var count:=pos.size()/3
		var v:=PackedVector3Array()
		var normals:=PackedVector3Array()
		v.resize(count)
		normals.resize(count)
		for i in count:
			var a:=i*3
			v[i]=Vector3(pos[a],pos[a+1],pos[a+2])
			normals[i]=Vector3(normal[a],normal[a+1],normal[a+2])
		var arrays:=[]
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=v
		arrays[Mesh.ARRAY_NORMAL]=normals
		var mesh:=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		var keys:Array[Transform3D]=[]
		for f in row.poses:
			keys.append(Transform3D(Vector3(f[0],f[1],f[2]),Vector3(f[3],f[4],f[5]),Vector3(f[6],f[7],f[8]),Vector3(f[9],f[10],f[11])))
		dst.append([mesh,row.name,row.role,keys])
	models[id]=dst
	return dst

func _piece(root:Node3D,mesh:Mesh,title:String,mat:Material)->MeshInstance3D:
	var obj:=MeshInstance3D.new()
	obj.name=title
	obj.mesh=mesh
	obj.material_override=mat
	root.add_child(obj)
	return obj

## Each pod has a dedicated position in pad-local coordinates. Eleven measured
## feet carry the three webs, without a floating lower plate.
var rib_cache:={}
var pod_faces:Dictionary={}
func _web(row:Array,pos:Array,variant:String)->ArrayMesh:
	var key:=variant+"/"+str(row[1])
	if rib_cache.has(key):return rib_cache[key]
	var arrays:Array=row[0].surface_get_arrays(0)
	var pts:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
	var top:float=pos[3]-.111
	for j in pts.size():
		var p:=pts[j]
		if p.y<.1:
			var n:=clampi(roundi((p.z+1.27)*3./1.27),0,6)
			var idx:=4+int(n/2) if absf(p.x)<.2 else (0 if p.x<0. else 7)+int(n/2)
			var orig:float=-.076 if absf(p.x)<.2 else -.135
			p.y=pos[6+idx]-pos[1]-.17+(p.y-orig)
		else:
			p.y=top+p.y-.281
		p.x*=pos[4]
		p.z*=pos[5]
		pts[j]=p
	for j in range(0,pts.size(),3):
		var face:Vector3=(pts[j+1]-pts[j]).cross(pts[j+2]-pts[j]).normalized()
		if face.dot(normals[j])<0.:face=-face
		for k in 3:normals[j+k]=face
	arrays[Mesh.ARRAY_VERTEX]=pts
	arrays[Mesh.ARRAY_NORMAL]=normals
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	rib_cache[key]=mesh
	return mesh

func _coupler(root:Node3D,col:Dictionary,pos:Array,variant:String):
	var base:=Node3D.new()
	base.name="Saddle"
	root.add_child(base)
	for row in _asset("su37_ribs"):
		if row[1] in ["saddle_sides","saddle_center"]:
			_piece(base,_web(row,pos,variant),row[1],col[row[2]])
		else:
			var piece:=_piece(base,row[0],row[1],col[row[2]])
			var length:float=maxf(.90,pos[5]) if variant.contains("/pod16/") else pos[5]
			piece.scale=Vector3(pos[4],1.4,length)
			piece.position.y=pos[3]-.504



func _make(pad:Node3D,k:String,i:int,id:String,start:bool):
	var arr:Array=_asset(id)
	if arr.is_empty():return null
	if not pod_faces.has(k) or not pod_faces[k].has(id):return null
	var pos:Array=pod_faces[k][id][i]
	var root:=Node3D.new()
	root.name=NODE[i]
	root.position=Vector3(pos[0],pos[1],pos[2])
	pad.add_child(root)
	var colors:={}
	for role in ["armor","frame","accent","trim","nose","round","light"]:
		var mat:=StandardMaterial3D.new()
		mat.cull_mode=BaseMaterial3D.CULL_DISABLED
		mat.metallic=.55 if role in ["frame","trim"] else .20
		mat.roughness=.55 if role in ["armor","frame"] else .37
		colors[role]=mat
	colors.warning=colors.accent.duplicate()
	colors.warning.albedo_color=Color("e58921")
	var h:float=pos[3]
	var tomcat:=k=="f14" and id=="phenix"
	var sg:=1. if i==1 else -1.
	var casing:ArrayMesh
	if tomcat:
		# Legacy external preview. Reuse the same carrier and remove the
		# original solid island without touching the cached source mesh.
		var cradle:=Cradle.mesh(self)
		for row in arr:
			if row[1]=="phenix_frame":casing=Cradle.frame(row[0],0,Vector3.ZERO)
		if not cradle or not casing:
			root.free()
			return null
		var bracket:=_piece(root,cradle,"Saddle",null)
		bracket.transform=root.transform.affine_inverse()*Cradle.seat(sg)
		bracket.set_surface_override_material(0,colors.armor)
		bracket.set_surface_override_material(1,colors.trim)
		bracket.set_surface_override_material(2,colors.frame)
	else:_coupler(root,colors,pos,k+"/"+id+"/"+str(i))
	var shell:=Node3D.new()
	shell.name="Container"
	root.add_child(shell)
	var length:float=LENGTH[id]
	var b:=Basis.from_scale(Vector3(-length if i==0 else length,length,length))
	shell.transform=Transform3D(b,Vector3(0,h,0)-b*SOCKET[id])
	var moving:=[]
	if tomcat:
		shell.transform=root.transform.affine_inverse()*Cradle.cell(sg)*Transform3D(b,Vector3.ZERO)
	for row in arr:
		var skin:Mesh=casing if tomcat and row[1]=="phenix_frame" else row[0]
		var obj:=_piece(shell,skin,row[1],colors[row[2]])
		if row[3].size()>1:moving.append([obj,row[3]])
	root.set_meta("pod",id)
	root.set_meta("joints",moving)
	root.set_meta("paints",colors)
	animate(root,1. if start else 0.)
	return root

func animate(root:Node3D,t:float)->void:
	for joint in root.get_meta("joints"):
		var frames:Array=joint[1]
		var p:=t*(frames.size()-1)
		var a:=mini(int(p),frames.size()-2)
		var begin:Transform3D=frames[a]
		joint[0].transform=begin.interpolate_with(frames[a+1],p-a)
	root.set_meta("aperture",t)

func _color(root:Node3D,m,k:String,local:bool):
	var p:Dictionary=m.style_state.get("v3_P",{})
	if p.is_empty():return
	var scheme=host.original_paint
	var stock:bool=scheme.active(k) if local else scheme.matches(k,m.livery)
	var palette:Dictionary=scheme.PAINT[k] if stock else p
	var stamp:=hash([palette,m.livery.get("main",""),m.livery.get("trim",""),m.livery.get("accent","")])
	if stamp==root.get_meta("pigment",-1):return
	root.set_meta("pigment",stamp)
	var map:={"armor":"lt","frame":"fr","accent":"red","light":"glow","trim":"dk"}
	var c:Dictionary=root.get_meta("paints")
	for role in map:
		var val=palette.get(map[role],Color.GRAY)
		var paint:Color=Color.from_string(val,Color.GRAY) if val is String else val
		c[role].albedo_color=Color(paint,1.)
	c.trim.albedo_color=c.trim.albedo_color.lerp(Color("9caaaf"),.31)
	c.round.albedo_color=Color("cbc9bd").lerp(c.armor.albedo_color,.17)
	c.nose.albedo_color=Color("bd4230") if root.get_meta("pod") in ["phenix","aim54cpp","mltms18"] else Color("343f4a")
	c.light.emission_enabled=true
	c.light.emission=c.light.albedo_color
	c.light.emission_energy_multiplier=1.45

func _mask(m,i:int):
	var slots=m.style_state.get("v3_pint",[])
	if slots.size()>i and is_instance_valid(slots[i].get("base")):slots[i].base.hide()
	for name in ["v3_t87","v3_t87_dormant"]:
		var pair=m.style_state.get(name,[])
		if pair.size()>i and is_instance_valid(pair[i]):pair[i].hide()

# The fixed tubes are part of the static hull. Two empty nodes carry
# selection state only. Their projectile meshes are shared with AIM-54CPP.
const R77=preload("res://scripts/xinba/research/R77.gd")
const BMPT_SOCKET:=["XBFixedL","XBFixedR"]
var bmpt_paints:={}
func r77_mount(m,side:int)->Node3D:
	var pads=m.style_state.get("v3_pads",[])
	if pads.size()!=2 or not is_instance_valid(pads[side]):return null
	return _fixed_mount(pads[side],side,"r77")

func bmpt_mount(m:Node3D,side:int)->Node3D:
	return _fixed_mount(m,side,"bmpt54")

func _fixed_mount(m:Node3D,side:int,id:String)->Node3D:
	var mount:=m.get_node_or_null(BMPT_SOCKET[side]) as Node3D
	if mount:return mount
	if bmpt_paints.is_empty():
		var colors:={"round":"c2c9bc","nose":"a13426","accent":"f3b954","frame":"282d30","trim":"69706d"}
		for role in colors:
			var mat:=StandardMaterial3D.new()
			mat.cull_mode=BaseMaterial3D.CULL_DISABLED
			mat.albedo_color=Color(colors[role])
			mat.metallic=.4
			mat.roughness=.46
			bmpt_paints[role]=mat
	mount=Node3D.new()
	mount.name=BMPT_SOCKET[side]
	mount.set_meta("pod",id)
	mount.set_meta("side",side)
	mount.set_meta("paints",bmpt_paints)
	mount.set_meta("aperture",0.)
	m.add_child(mount)
	return mount

func sync(m,ids:Array,lids:Array,local:=true,slot:=-1,extra:=0):
	var k:String=m.style_id()
	if k=="su30t4":
		if slot>=0 and ids==["r77","r77"]:
			for i in 2:
				var fixed:=r77_mount(m,i)
				if fixed:
					var open:bool=lids[i] and not missiles.discarded(slot,i)
					R77.update(fixed,open,missiles.fired.get(Vector2i(slot,i),0))
		return
	if k=="bmpt":
		if slot>=0 and ids==["bmpt54","bmpt54"]:
			for i in 2:
				var ready:bool=lids[i] and not missiles.discarded(slot,i)
				bmpt_mount(m,i).set_meta("aperture",1. if ready else 0.)
		return
	var pads=m.style_state.get("v3_pads",[])
	if pads.size()!=2 or not mounts.has(k):return
	for i in 2:
		var pad=pads[i]
		if not is_instance_valid(pad):continue
		var root=pad.get_node_or_null(NODE[i])
		var id:String=ids[i]
		# Hangar calls omit the slot and always show the saved, full loadout.
		if local and id in IDS and not can_equip(k,id):id=""
		if is_instance_valid(root) and root.get_meta("pod")!=id:
			pad.remove_child(root)
			root.queue_free()
			root=null
		if not id in IDS:continue
		if extra & (1<<i):
			if k!="f14" or id!="phenix":continue
		else:_mask(m,i)
		if slot>=0 and missiles.discarded(slot,i):
			if is_instance_valid(root):missiles.cast_off(root,slot,i)
			continue
		if not root:root=_make(pad,k,i,id,lids[i])
		if not root:continue
		_color(root,m,k,local)
		var used:int=missiles.fired.get(Vector2i(slot,i),0) if slot>=0 else 0
		if used>0:
			if root.get_meta(&"xb_rounds",0)!=(1<<used)-1:
				missiles.round_model.launch(root,used-1)
		elif root.has_meta(&"xb_rounds"):
			missiles.round_model.reset(root)
		var target:=1. if lids[i] else 0.
		var t:float=root.get_meta("aperture",0.)
		if t!=target:animate(root,move_toward(t,target,minf(.12,m.get_process_delta_time() if not host.combat else m.get_physics_process_delta_time())/.86))

func play(sc,m,picks:Array,extra:=0)->Array:
	if scene_id!=sc.get_instance_id():
		scene_id=sc.get_instance_id()
		opened=[false,false]
		flip=false
	for i in 2:
		active[i]=(picks[i] in IDS or picks[i] in ["bmpt54","r77"]) and not missiles.discarded(missiles.owner,i)
		if not active[i]:opened[i]=false
		elif flip:opened[i]=not opened[i]
	flip=false
	sync(m,picks,opened,true,missiles.owner,extra)
	var count:=0 if m.style_id() in ["bmpt","su30t4"] else active.count(true)
	if sc.player.get_meta(&"xb_pod_count",0)!=count:sc.player.set_meta(&"xb_pod_count",count)
	return opened
