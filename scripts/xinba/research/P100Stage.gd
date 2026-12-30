extends RefCounted
# Only these two integrated racks are discarded. The lower 4x16 grids, arms
# and jump units live on the original shoulder meshes.
const Parts=preload("res://scripts/xinba/research/P100Mesh.gd")
const PER:=32
var debris:=[]
var age:=0.
var detached:=false

func _drop(r,side:int,root:Node3D)->void:
	var pad=root.get_meta("r77_pad",null)
	if not is_instance_valid(pad):return
	var pose:Transform3D=pad.global_transform
	var m=Parts.jettison(pad)
	if not is_instance_valid(m):return
	var sc=r.w.get_tree().current_scene
	var world=sc.world_root
	var pivot:=Node3D.new()
	pivot.name="EmptyR77_"+str(side)
	world.add_child(pivot)
	var side_x:=1. if side==1 else -1.
	pivot.global_transform=Transform3D(pose.basis.orthonormalized(),pose*Vector3(side_x*.457097,4.894054,3.330567))
	pivot.add_child(m)
	m.global_transform=pose
	var v:Vector3=sc.player.vel+pose.basis.orthonormalized()*Vector3(side_x*5.3,3.7,6.1)
	debris.append([pivot,pivot.position,v,pivot.basis,side_x])

# A service or an editor refit rebuilds the model and the stock launcher.
# Weapons lasts for the sortie. Compare native respawn counts on mount only.
func on_mount(r)->void:
	var post=preload("res://scripts/op_respawn.gd").live
	if not is_instance_valid(post):return
	var prior:Array=r.w.get_meta(&"xb_t4_rack",[])
	r.w.set_meta(&"xb_t4_rack",[post.respawned,r])
	if prior.size()!=2 or prior[0]!=post.respawned:return
	var old=prior[1]
	if not is_instance_valid(old) or old.p100==null:return
	if old.p100.detached:
		_deploy(r,true)
		if not detached:
			r.left=0
			r._load(false)
			return
	r.left=old.left
	r._used=old._used.duplicate()
	r._next=old._next
	for side in r._cells.size():
		for i in r._cells[side].size():
			var cell=r._cells[side][i]
			if is_instance_valid(cell):cell.visible=i>=r._used[side]
	if not detached:
		if r.left==0:r.fired_at=r.clock
		r.xb_draw()

func _deploy(r,restoring:=false)->void:
	if r.nodes.size()!=2:return
	var spec:Dictionary=load("res://scripts/equipment.gd").rack("pod16")
	if spec.is_empty() or spec.get("pj")==null:return
	for root in r.nodes:
		if not is_instance_valid(root):return
	for side in 2:
		var root:Node3D=r.nodes[side]
		if restoring:
			var pad=root.get_meta("r77_pad",null)
			if is_instance_valid(pad):
				var removed=Parts.jettison(pad)
				if is_instance_valid(removed):removed.free()
		else:_drop(r,side,root)
		var cells:Array[Node3D]=[]
		for j in PER:
			var cell:=root.get_node_or_null("Missile"+str(j+1)) as Node3D
			if not cell:
				cell=Node3D.new()
				cell.name="Missile"+str(j+1)
				root.add_child(cell)
			cell.position=Parts.cell(side,j)
			cell.basis=Basis.looking_at(Parts.normal(side),Vector3.FORWARD)
			cells.append(cell)
		r._cells[side]=cells
	# Native Type 92 projectile & seeker, two 16-round banks per shoulder.
	# Do not replace the weapon or the live launcher and its control binding.
	r.id="pod16"
	r.pk=spec.pj
	r.per=PER
	r.cap=2*PER
	r.left=r.cap
	r.muzzle=Parts.cell(0,0)
	r.salvo=spec.salvo
	r.gap=spec.gap
	r._next=0
	r._used=PackedInt32Array([0,0])
	r._queue=0
	r._k=0
	r._t=0.
	r._targets.clear()
	r.buffered.clear()
	r.rest=0.
	r.aperture=0.
	r._load(true)
	detached=true
	if r.trace:print("P100 STAGE left ",r.left," cap ",r.cap," debris ",debris.size()," per ",r.per," range ",r.pk.lock_range," cone ",r.pk.lock_cone)

func tick(r,dt:float)->void:
	if not detached:
		if r.left==0 and r._queue<=0 and r.fired_at>=0. and r.clock-r.fired_at>=.5-1e-5:_deploy(r)
		return
	if debris.is_empty():return
	age+=dt
	for rec in debris:
		var p=rec[0]
		if not is_instance_valid(p):continue
		p.position=rec[1]+rec[2]*age+Vector3.DOWN*(7.5*age*age)
		p.basis=rec[3]*Basis(Vector3.FORWARD,rec[4]*age*1.4)*Basis(Vector3.RIGHT,age*.77)
		if age>=3.2 or p.position.y<r.w.get_node("/root/Terrain").ground(p.position)-3.5:p.queue_free()
	if age>=3.2:debris.clear()
