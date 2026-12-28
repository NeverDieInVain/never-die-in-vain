extends RefCounted
# Rigid, fully textured BMPT. Existing weapons still have their transforms for
# game logic, but the hull already contains its own barrels and launch tubes.
const SOURCE:="xinba/tsf/bmpt/bmpt.glb"
const STATE:=&"_xb_bmpt_view"
static var surfaces:Array=[]
static var load_failed:=false

static func muzzle(side:int)->Vector3:
	return Vector3(-.287255 if side==0 else .287255,6.758057,-4.180063)

static func tube(side:int,index:int)->Vector3:
	var sign_x:=-1. if side==0 else 1.
	if index%2==0:return Vector3(2.098475*sign_x,7.256974,-.339914)
	return Vector3(2.618558*sign_x,7.136024,-.339914)

static func _collect(node:Node,parent:Transform3D)->void:
	var here:=parent
	if node is Node3D:here=parent*node.transform
	if node is MeshInstance3D and node.mesh:
		surfaces.append([node.mesh,here])
	for child in node.get_children():_collect(child,here)

static func _read()->bool:
	if not surfaces.is_empty():return true
	if load_failed:return false
	load_failed=true
	var raw:=PackedByteArray()
	if FileAccess.file_exists("res://"+SOURCE):
		raw=FileAccess.get_file_as_bytes("res://"+SOURCE)
	if raw.is_empty():return false
	var document:=GLTFDocument.new()
	var state:=GLTFState.new()
	if document.append_from_buffer(raw,"res://xinba/tsf/bmpt/",state)!=OK:return false
	var root:=document.generate_scene(state)
	if root==null:return false
	_collect(root,Transform3D.IDENTITY)
	root.free()
	if surfaces.is_empty():return false
	load_failed=false
	return true

static func _release(m,view:Dictionary)->void:
	for item in view.parked.values():
		var part=item.get_ref()
		if is_instance_valid(part) and part.get_parent()==m:part.show()
	if is_instance_valid(view.body):
		if view.body.get_parent()==m:m.remove_child(view.body)
		view.body.queue_free()
	m.remove_meta(STATE)

static func apply(m)->void:
	var view:Dictionary=m.get_meta(STATE,{})
	if m.style_id()!="bmpt":
		if not view.is_empty():_release(m,view)
		return
	if not view.is_empty() and (not is_instance_valid(view.body) or view.body.get_parent()!=m or view.body.is_queued_for_deletion()):
		_release(m,view)
		view={}
	if view.is_empty():
		if not _read():return
		var body:=Node3D.new()
		body.name="BMPTBody"
		for surface in surfaces:
			var mi:=MeshInstance3D.new()
			mi.mesh=surface[0]
			mi.transform=surface[1]
			body.add_child(mi)
		m.add_child(body)
		view={"body":body,"parked":{}}
		m.set_meta(STATE,view)
	for child in m.get_children():
		if child==view.body or not child is Node3D or not child.visible:continue
		view.parked[child.get_instance_id()]=weakref(child)
		child.hide()
