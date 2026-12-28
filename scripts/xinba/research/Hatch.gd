extends RefCounted
## Native missile scenes use the last export pose as their reference pose.
## Restore the original tracks in rack-local coordinates, never changing
## MissileN or its visibility. Ammo, sockets and launches stay with NDIV.
const LENGTH := {"phenix":7.55, "aim54cpp":6.75, "pod16":8.35, "mltms18":7.55, "r376m":7.2}
const SOCKET := {"phenix":Vector3(-.060,-.143,.058), "aim54cpp":Vector3(0,-.240,.031), "pod16":Vector3(0,-.120,.02), "mltms18":Vector3(0,-.178,.034), "r376m":Vector3(0,-.24617,0)}
const STATE := &"_xb_native_hatches"
const MIRROR := Transform3D(Basis.FLIP_X,Vector3.ZERO)
static var _tracks: Dictionary = {}

# The lid driver only needs hinge tracks. Keep a full-data fallback for
# replacements, missing companion files and independently repacked models.
static func _motion(path:String):
	var compact:=path.get_basename()+".hinges.json"
	if FileAccess.file_exists(compact):
		var data=JSON.parse_string(FileAccess.get_file_as_string(compact))
		if data is Dictionary and data.get("tracks") is Array and data.get("parts") is Array and data.get("source")==FileAccess.get_sha256(path):
			var items:=[]
			for part in data.parts:
				if not part is Array or part.size()!=2 or not part[0] is String or not (part[1] is float or part[1] is int):break
				var i:=int(part[1])
				if i<0 or i>=data.tracks.size() or not data.tracks[i] is Array:break
				items.append({"name":part[0],"poses":data.tracks[i]})
			if not items.is_empty() and items.size()==data.parts.size():return items
	return JSON.parse_string(FileAccess.get_file_as_string(path))

static func _read(id:String) -> Dictionary:
	if _tracks.has(id):
		return _tracks[id]
	var tracks := {}
	_tracks[id] = tracks
	var path := "res://xinba".path_join("NDIV_Research/Pods/"+id+".json")
	if not FileAccess.file_exists(path):
		return tracks
	var parts = _motion(path)
	if not parts is Array:
		return tracks
	var common := {}
	for part in parts:
		var keys:Array = part.get("poses",[])
		if keys.size()<2:
			continue
		# Several mesh/material groups share one physical hinge.
		var code := hash(keys)
		if not common.has(code):
			var poses:Array[Transform3D] = []
			for f in keys:
				poses.append(Transform3D(Vector3(f[0],f[1],f[2]),Vector3(f[3],f[4],f[5]),Vector3(f[6],f[7],f[8]),Vector3(f[9],f[10],f[11])))
			common[code] = {"keys":poses,"inv":poses[-1].affine_inverse(),"key":code}
		tracks[part.name] = common[code]
	return tracks

static func _bind(m:Node3D, id:String) -> Dictionary:
	var data := {"id":id,"racks":[]}
	var tracks := _read(id)
	if tracks.is_empty():
		return data
	for anchor in m.find_children("Missile1","Node3D",true,false):
		var root := anchor.get_parent() as Node3D
		# The legacy side fit and fixed shoulder launchers have their own
		# drivers; never animate a stock or third-party scene by name alone.
		if not is_instance_valid(root) or not root.get_node_or_null("Saddle") is MeshInstance3D:
			continue
		if not root.scene_file_path.is_empty() and root.scene_file_path!="res://xinba/mod_assets/ndiv_racks/"+id+".tscn":
			continue
		var groups := {}
		for obj in root.find_children("*","MeshInstance3D",true,false):
			var key := str(obj.name)
			if not tracks.has(key):
				continue
			var parent := obj.get_parent() as Node3D
			if parent!=root and (parent.get_parent()!=root or not str(parent.name).begins_with("Missile")):
				continue
			var track:Dictionary = tracks[key]
			var code:int = track.key
			if not groups.has(code):
				groups[code] = {"curve":track,"meshes":[]}
			groups[code].meshes.append([obj, parent if parent!=root else null])
		if not groups.is_empty():
			data.racks.append({"root":root,"first":anchor,"groups":groups.values(),"last":-1.0,"port":false})
	if not data.racks.is_empty():
		m.set_meta(STATE,data)
	return data

static func _valid(data:Dictionary,id:String) -> bool:
	if data.get("id","")!=id or data.racks.is_empty():
		return false
	for slot in data.racks:
		if not is_instance_valid(slot.root) or not slot.root.is_inside_tree() or slot.root.is_queued_for_deletion() or not is_instance_valid(slot.first):
			return false
	return true

static func show_lids(m, fraction:float) -> void:
	if not is_instance_valid(m) or not m is Node3D or not m.is_inside_tree():
		return
	var id := str(m.livery.get("rack",""))
	if not LENGTH.has(id):
		return
	var data:Dictionary = m.get_meta(STATE,{})
	if not _valid(data,id):
		data = _bind(m,id)
	var t := clampf(fraction,0.0,1.0)
	var scale_m:float = LENGTH[id]
	var origin:Vector3 = Vector3(0,.64,0)-SOCKET[id]*scale_m
	for slot in data.racks:
		# Hull.gd mirrors the mesh vertices and MissileN X positions on
		# the left. Missile1 starts at x=-.3923667 in the unmirrored Phenix.
		var port:bool = id=="phenix" and slot.first.position.x>0.0
		if slot.last==t and slot.port==port:
			continue
		slot.last=t
		slot.port=port
		for group in slot.groups:
			var delta := Transform3D.IDENTITY
			if t<1.0:
				var keys:Array = group.curve.keys
				var tick := t*(keys.size()-1)
				var i := mini(floori(tick),keys.size()-2)
				var at:Transform3D = keys[i].interpolate_with(keys[i+1],tick-i)
				delta=at*group.curve.inv
				delta.origin=origin+delta.origin*scale_m-delta.basis*origin
				if port:
					delta=MIRROR*delta*MIRROR
			for link in group.meshes:
				var mesh:MeshInstance3D = link[0]
				if not is_instance_valid(mesh):
					continue
				var parent:Node3D = link[1]
				if parent==null or t>=1.0:
					mesh.transform=delta
				else:
					# The original launch motion raises the noses before
					# firing. Apply only to the mesh under the game socket.
					mesh.transform=parent.transform.affine_inverse()*delta*parent.transform
