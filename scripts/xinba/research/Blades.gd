extends RefCounted
# The native sword owns input, reach, animations, pylon attachment and damage.
# Only swap render resources on the local Type 79 instances.
const FILE := "user://Xinba_Melee.cfg"
const STOCK := "B03"
const KEEP := &"xb_t79_stock"
const ITEMS := [
	["B01","74 式长刀","Type 74 Longsword","OFPFree"],
	["B02","77 式长刀 / 歼系弯刃","Type 77 / J-series Saber","异种武御雷"],
	["B03","79 式近接战斗长刀","Type 79 Close Combat Blade","Cigar-Frog Games"],
	["B04","BWS 族长刀","BWS Longsword","异种武御雷"],
	["B14","96 式弧刃","Type 96 Curved Blade","异种武御雷"],
	["B15","BWS-3 镂空重剑","BWS-3 Greatsword","异种武御雷"],
	["B17","R-60 弯刀","R-60 Saber","异种武御雷"],
	["B18","Forcate 钩刃","Forcate Hook Blade","异种武御雷"],
	["B27","反刃型长刀","Reverse-edge Longsword","Xinba"]
]
var selected := STOCK
var _library := {}
var _live := {}

func index_of(id:String)->int:
	for i in ITEMS.size():
		if ITEMS[i][0]==id:return i
	return -1

func _init()->void:
	var config:=ConfigFile.new()
	if FileAccess.file_exists(FILE) and config.load(FILE)==OK:
		var id:=str(config.get_value("skin","type79",STOCK))
		if index_of(id)>=0:selected=id

func _mesh(id:String)->Mesh:
	if id==STOCK:return null
	if _library.has(id):return _library[id]
	if index_of(id)<0:return null
	var path:="res://xinba".path_join("NDIV_Research/Blades/%s.glb"%id)
	var result:Mesh
	if FileAccess.file_exists(path):
		var doc:=GLTFDocument.new()
		var state:=GLTFState.new()
		if doc.append_from_buffer(FileAccess.get_file_as_bytes(path),path.get_base_dir(),state)==OK:
			var root:=doc.generate_scene(state)
			if root:
				var parts:=root.find_children("*","MeshInstance3D",true,false)
				if root is MeshInstance3D:parts.push_front(root)
				if parts.size()==1:result=parts[0].mesh
				root.free()
	if result!=null:result.resource_name="Xinba_"+id
	else:push_warning("Type 79 skin unavailable, keeping the stock blade: "+id)
	_library[id]=result
	return result

func choose(id:String)->bool:
	if index_of(id)<0:return false
	if id!=STOCK and _mesh(id)==null:return false
	var config:=ConfigFile.new()
	config.set_value("skin","type79",id)
	if config.save(FILE)!=OK:return false
	selected=id
	for key in _live.keys():
		var mi=_live[key].get_ref()
		if is_instance_valid(mi):_apply(mi)
		else:_live.erase(key)
	return true

static func _matches(mesh:Mesh)->bool:
	if not mesh is ArrayMesh:return false
	var box:=mesh.get_aabb()
	return box.size.distance_squared_to(Vector3(.37,10.4136,3.253159))<.000001 and box.position.distance_squared_to(Vector3(-.185,-1.371497,-1.215985))<.000001

func added(n:MeshInstance3D)->void:
	if n.name in [&"pylon_sword",&"sword",&"sword2"] or _matches(n.mesh):
		_register.call_deferred(weakref(n))

func _register(ref:WeakRef)->void:
	var mi:=ref.get_ref() as MeshInstance3D
	if not is_instance_valid(mi) or not mi.is_inside_tree() or not _matches(mi.mesh):return
	var sc:=mi.get_tree().current_scene
	if is_instance_valid(sc) and sc.has_method("my_tsf"):
		var player=sc.get("player_model")
		var arms=sc.get("fp_arms")
		if not (is_instance_valid(player) and player.is_ancestor_of(mi)) and not (is_instance_valid(arms) and arms.is_ancestor_of(mi)) and mi.find_parent("FpSwordGhost")==null:return
	var id:=mi.get_instance_id()
	if not _live.has(id):
		_live[id]=ref
		mi.tree_exiting.connect(_forget.bind(id),CONNECT_ONE_SHOT)
	mi.set_meta(KEEP,[mi.mesh,mi.material_override])
	_apply(mi)

func _forget(id:int)->void:
	var ref=_live.get(id)
	if ref!=null:
		var mi=ref.get_ref()
		if is_instance_valid(mi) and mi.has_meta(KEEP):
			var data:Array=mi.get_meta(KEEP)
			mi.mesh=data[0]
			mi.material_override=data[1]
			mi.remove_meta(KEEP)
	_live.erase(id)

func _apply(mi:MeshInstance3D)->void:
	if not mi.has_meta(KEEP):return
	var original:Array=mi.get_meta(KEEP)
	var replacement:=_mesh(selected)
	mi.mesh=replacement if replacement!=null else original[0]
	mi.material_override=original[1] if replacement==null or original[1] is ShaderMaterial else null
