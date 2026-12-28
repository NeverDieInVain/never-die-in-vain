extends RefCounted
## Same models, material and phase data as Infantry. The simulation supplies world transforms.
const Line = preload("res://scripts/infantry.gd")
class Entry:
	var id:int
	var level:int
	var slot:int
	var xf:Transform3D
	var data:Color
var batches:Array[MultiMesh]=[]
var members:Array=[[],[],[]]
var active:Dictionary={}
var slots:Array[Entry]=[]
var elapsed:=0.0
var camera:=Vector3.ZERO
var inset:Camera3D
var near_r:=Line.NEAR_R  # (Infantry.near_r(): 30 m on POTATO and LOW)
var magnification:=1.0

func setup(create:Callable)->bool:
	if not Line.ready_v2():
		return false
	var mat:=ShaderMaterial.new()
	mat.shader=load("res://shaders/soldier.gdshader")
	mat.set_shader_parameter("v2",true)
	mat.set_shader_parameter("placed_squad",true)
	mat.set_shader_parameter("tex",Line._tex)
	for mesh in [Line._mesh,Line._mid_mesh,Line._far_mesh]:
		batches.append(create.call(mesh,0,mat))
	return true

func tick(dt:float, eye:Vector3)->void:
	camera=eye
	elapsed-=dt
	if elapsed>0.0:return
	elapsed=Line.LOD_EVERY
	near_r=Line.near_r()
	var z=Game.zoom
	inset=z.cam if z!=null and z.shown else null
	magnification=maxf(1.0,float(z.magnification())) if is_instance_valid(inset) else 1.0
	for e:Entry in active.values():
		var level:=choose(e.xf.origin)
		if level!=e.level:
			detach(e)
			attach(e,level)

func choose(pos:Vector3)->int:
	var d:=pos.distance_squared_to(camera)
	if is_instance_valid(inset) and inset.is_position_in_frustum(Game.to_render(pos+Vector3.UP)):
		d=minf(d,(inset.global_position+Game.origin).distance_squared_to(pos)/(magnification*magnification))
	if d>Line.NEAR_END*Line.NEAR_END:return -1
	if not Game.mid_lod or d<=near_r*near_r:return 0
	return 1 if d<=Line.FAR_R*Line.FAR_R else 2

func write(e:Entry,reset:bool)->void:
	var mm:=batches[e.level]
	mm.set_instance_transform(e.slot,e.xf)
	if reset:
		mm.set_instance_custom_data(e.slot,e.data)
		mm.reset_instance_physics_interpolation(e.slot)

func attach(e:Entry,level:int)->void:
	e.level=level
	if level<0:return
	var mm:=batches[level]
	var group:Array=members[level]
	e.slot=group.size()
	if mm.instance_count<=e.slot:
		mm.instance_count=maxi(16,2*e.slot)
		for old:Entry in group:write(old,true)
	group.append(e)
	write(e,true)
	mm.visible_instance_count=group.size()

func detach(e:Entry)->void:
	if e.level<0:return
	var group:Array=members[e.level]
	var last:Entry=group.pop_back()
	if last!=e:
		group[e.slot]=last
		last.slot=e.slot
		write(last,true)
	batches[e.level].visible_instance_count=group.size()

func hide(id:int)->void:
	var e:Entry=active.get(id)
	if e!=null:
		detach(e)
		active.erase(id)
		slots[id]=null

func place(id:int,xf:Transform3D,running:bool,phase:float)->void:
	var e:Entry=active.get(id)
	var pose:=float(Line.POSE_RUN if running else Line.POSE_IDLE)
	if e!=null:
		e.xf=xf
		var changed:=e.data.r!=pose
		e.data.r=pose
		if e.level>=0:write(e,changed)
		return
	e=Entry.new()
	e.id=id
	e.xf=xf
	e.data=Color(pose,phase/TAU,0,0)
	active[id]=e
	if slots.size()<=id:slots.resize(maxi(id+1,slots.size()*2))
	slots[id]=e
	attach(e,choose(xf.origin))
