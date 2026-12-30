extends Node
## Four-Blade Link. The stock sword controller retains inputs, costs, stowing,
## hand animations during attacks, and all existing blade hits.
const TIP := Vector3(0.,9.0421,2.0182)
const CHORD := -0.219603
const ARC=preload("res://scripts/xinba/research/J20Arc.gd")
var _arc:=0
var _saved:=[]
var _swords:=[]
var _unit:=0
var _open:=0.
var _hands:=0.
var _four:=false
var _clock:=0.
var _motion:=""
var _seq:=-1
var _ribbon=preload("res://scripts/xinba/research/J20Trace.gd").new()
var _hits=preload("res://scripts/xinba/research/J20Hits.gd").new()
var segments:=[]
var _source
var _muted:=[]
var _sim_pose:=Transform3D.IDENTITY
var _reach:=1.
var _phase:=0.
var _u:=0.
var _ground_turn:=false
var _rear_combo:=false
var _rendered:=[]
# Only populated on another pilot's rig. Both wrists use the actual arm chain.
var _arm_pose:=[]
var _body_pose:=[]
func _ready():
	process_physics_priority=14500
	process_priority=14500
	process_mode=Node.PROCESS_MODE_PAUSABLE
	get_tree().physics_frame.connect(_unpose)
	get_tree().process_frame.connect(_unpose)
	_source=get_parent()

func _exit_tree():
	_reset()

func _unpose():
	for pair in _saved:
		if is_instance_valid(pair[0]) and pair[0].transform.is_equal_approx(pair[1]):pair[0].transform=pair[2]
	_saved.clear()
	for n in _muted:
		if is_instance_valid(n):n.visible=true
	_muted.clear()

func _reset():
	_unpose()
	if _unit==0:return
	_unit=0
	_swords.clear()
	_arm_pose=[]
	_body_pose=[]
	_four=false
	_arc=ARC.NONE
	_rear_combo=false
	_ground_turn=false
	_reach=1.
	_motion=""
	_seq=-1
	_hands=0.
	_open=0.
	_clock=0.
	segments.clear()
	_rendered.clear()
	_ribbon.reset()
	if _hits:_hits.reset()

func _transform(n:Node3D,xf:Transform3D):
	var before=n.transform
	n.global_transform=xf
	_saved.append([n,n.transform,before])

func _rotate(n:Node3D,rot:Basis):
	_transform(n,Transform3D(rot*n.global_basis,n.global_position))

func _usable(sc)->bool:
	if not is_instance_valid(sc) or not sc.is_node_ready() or not is_instance_valid(sc.get("player_model")):return false
	if not is_instance_valid(_source.account) or not _source.account.j20_blades_unlocked():return false
	if _source.net.online():
		var coop=_source.get_node("SpecialWeapons").coop
		if not coop.active or not coop.j20_enabled or coop.host.sc!=sc:return false
	var p=sc.get("player")
	var s=sc.get("sword")
	var m=sc.player_model
	return is_instance_valid(p) and is_instance_valid(s) and m.style_id()=="j20" and p.alive and p.phase=="mech" and not p.locked_out and p.input_enabled and s.drawn and s.dual() and m.sword_held and m.sword2_held and p.parts.get("l_arm",0.)>0 and p.parts.get("r_arm",0.)>0

func _resolve(m):
	_swords=[m.sword2_node(),m.sword_node()]
	var racks=m.style_state.get("v3_pint",[])
	for i in 2:
		_swords.append(racks[i].get("sword") if i<racks.size() and racks[i] is Dictionary else null)

func _quad(sc)->bool:
	if sc.player_model.livery.get("pintle","")!="dualsword":return false
	for i in 2:
		var b=_swords[2+i]
		if not is_instance_valid(b) or not b.visible or sc.player.parts.get(["l_pintle","r_pintle"][i],0.)<=0.:return false
		if not sc.player_model.style_state.v3_pint[i].get("link") is Node3D:return false
	return true

func _physics_process(dt):
	var sc=get_tree().current_scene
	if not _usable(sc):
		_reset()
		return
	if sc.get("paused"):return
	var m=sc.player_model
	if _unit!=m.get_instance_id():
		_reset()
		_unit=m.get_instance_id()
		_resolve(m)
	if m.sword2_node()!=_swords[0] or m.sword_node()!=_swords[1]:_resolve(m)
	if not is_instance_valid(_swords[0]) or not is_instance_valid(_swords[1]):
		_reset()
		return
	var state=_detect(sc)
	_step(sc,state[0],state[1],state[2],dt)

func _detect(sc)->Array:
	var p=sc.player
	var s=sc.sword
	var right:=str(s.act)
	var left:=str(s.act2)
	var token:=int(s.seq)*65536+int(s.seq2)
	var u:=float(s.u if right!="" else s.u2)
	# Pivot direction alternates with the input. A stale noe_cut can survive
	# into a later move, so require an actual half-turn and the native cut ID.
	var pivot=p.pivot_t>=0. and is_equal_approx(absf(p.pivot_turn),PI)
	var airborne=p.noe and p.noe_cut and right=="levi" and s._noe_cut_n==p.pivot_count
	if pivot and (airborne or (right=="drill" and s.vari==4)):
		return ["spin",token,u]
	if p.hd_phase==2:
		return ["dash",int(p.hd_count),clampf((_clock if _motion=="dash" else 0.)/.55,0.,1.)]
	var pair=right!="" and left!="" and right not in ["draw","sheathe","parry","guard","ready","flourish"] and left not in ["draw","sheathe","parry","guard","ready","flourish"]
	if pair or right in ["levi","drill","lunge","plunge","flurry","vault","sweep","spin"] or left in ["lunge","plunge","flurry","vault","sweep","spin"]:
		return ["skill",token,u]
	if p.noe and not p.grounded and not p.hover and not p.haf and right in ["","brace","noe"] and left in ["","brace","noe"]:return ["noe",0,0.]
	return ["",-1,0.]

func _spin_arc(sc,action:String)->int:
	var p=sc.player
	var s=sc.sword
	if action=="skill" and s.act=="ground" and s.act2=="ground" and s.spin_turning():
		return ARC.GROUND if s.vari==5 else ARC.LOOP
	# A real large rotation is distinct from a Q+D / E+A half-turn,
	# the short double-tap flurry, and leftover state after cancellation.
	if p.pivot_t<0. or absf(p.pivot_turn)<TAU-.001 or p.flurry or p.blend:return ARC.NONE
	if action=="skill" and s.act=="levi" and s.act2=="levi" and s._kills(s.act):return ARC.AIR
	if action=="noe" and not p.pirou and s._edge()>0.:return ARC.ROLL
	return ARC.NONE

func _step(sc,action:String,seq:int,u:float,dt:float):
	var m=sc.player_model
	var quad=_quad(sc)
	# Keep both edges attached to the unmodified wrists in cruise.
	if not quad and action=="noe" and _motion!="noe":_ribbon.reset()
	var attacking=action=="skill" or action=="spin" or action=="dash"
	var cruise=action=="noe" or action=="dash"
	if action!=_motion or seq!=_seq or _four!=quad:
		_clock=0.
		_seq=seq
		_motion=action
		if _four!=quad:_ribbon.reset()
	_clock+=dt
	_four=quad
	_arc=ARC.NONE
	_open=move_toward(_open,1. if quad and (cruise or attacking) else 0.,dt*(8.5 if attacking else 3.4))
	_hands=move_toward(_hands,1. if cruise else 0.,dt*4.8)
	if attacking and not cruise:_hands=move_toward(_hands,0.,dt*16.)
	if sc.player.noe and action=="spin" and u>.82:_hands=smoothstep(.82,1.,u)
	if sc.player.noe and action=="" and sc.sword.act2=="levi":_hands=1.
	if not quad:
		_open=0.
		if action=="noe":_hands=0.
	if not quad and not cruise and action!="spin" and _hands<=0.:
		segments.clear()
		if _hits:_hits.reset()
		_ribbon.reset()
		return
	var reach:=1.
	if action=="spin":reach=1.4 if quad else 1.25
	elif cruise and sc.player.noe:reach=1.2
	var active=cruise or (attacking and m.sword_cutting())
	if active and quad:_arc=_spin_arc(sc,action)
	var phase=u
	_rear_combo=action=="skill" and sc.sword.act=="ground" and sc.sword.vari==3
	if _rear_combo:
		phase=clampf((u-.12)/.37,0.,1.) if u<.49 else clampf((u-.49)/.318,0.,1.)
	_ground_turn=action=="spin" and sc.sword.act=="drill"
	_reach=reach
	_phase=phase
	_u=u
	_pose(m)
	segments.clear()
	if active:
		# Apply the local pose at the current physics position and heading,
		# never at the camera's interpolated origin.
		_sim_pose=Transform3D(Basis(Vector3.UP,sc.player.yaw),sc.player.pos)
		_sample(segments,_sim_pose*m.global_transform.affine_inverse())
	_unpose()
	if _hits and (not _source.net.online() or _source.net.is_host()):_hits.tick(sc,segments,action,seq,dt,0,_arc,_sim_pose)

func _pose(m):
	if _motion=="noe" and not _four:return
	# Remote pilots otherwise keep varying stock NOE pitch during a ground
	# slash. Move the pelvis together with the torso so pins never detach.
	if _body_pose.size()==3:
		var hips:Node3D=m.torso.get_parent()
		_transform(hips,hips.get_parent().global_transform*Transform3D(Basis.from_euler(_body_pose[1]).scaled_local(hips.scale),_body_pose[0]))
		_transform(m.torso,hips.global_transform*Transform3D(Basis.from_euler(_body_pose[2]).scaled_local(m.torso.scale),m.torso.position))
	var root:Basis=m.global_basis.orthonormalized()
	# Level the shared shoulder line before aiming the individual arms. Pitch
	# is preserved and all four rack pins remain on the native back plate.
	if _hands>0.:
		var lateral:Vector3=(m.arms[1].global_position-m.arms[0].global_position).normalized()
		var align=Quaternion(lateral,root.x)
		_rotate(m.torso,Basis(Quaternion.IDENTITY.slerp(align,smoothstep(0.,1.,_hands))))
	for i in 2:
		if _arm_pose.size()==2:_swing_arm(m,i,root,_arm_pose[i])
		elif _hands>0.:_spread(m,i,root,smoothstep(0.,1.,_hands),_four,_motion,_u)
		if _four:_rack(m,i,root,smoothstep(0.,1.,_open),_motion,_phase)

func _sample(points:Array,xf:Transform3D):
	for i in (4 if _four else 2):
		var b:Node3D=_swords[i]
		var a:Vector3=xf*b.global_position
		var stock:Vector3=xf*b.to_global(TIP)
		points.append({"id":i,"a":a,"stock":stock,"b":a+(stock-a)*_reach,"curve":xf*b.to_global(Vector3(0.,4.52,-.15))-(a+stock)*.5})

func _process(dt):
	# The native renderer interpolates the player, torso and wrists separately.
	# Pose after that pass and use the same edge function on the visible frame.
	# Hit tests run at fixed physics ticks only.
	if _unit==0:return
	var sc=get_tree().current_scene
	if not is_instance_valid(sc) or sc.get("paused"):return
	var m=instance_from_id(_unit)
	if not is_instance_valid(m) or not m.is_inside_tree() or sc.get("player_model")!=m:return
	_render(m,sc.world_root,dt,sc.sword.get("_trail_mi"))

func _render(m,world,dt,local_trail=null):
	if _motion=="noe" and not _four:return
	if not is_instance_valid(world) or not m.is_inside_tree():return
	if not _four and _motion=="" and _open<=0. and _hands<=0. and not is_instance_valid(_ribbon.node):return
	if not _four and _motion=="skill" and _hands<=0.:return
	for i in (4 if _four else 2):
		if not is_instance_valid(_swords[i]) or not _swords[i].is_inside_tree():return
	_pose(m)
	_rendered.clear()
	if not segments.is_empty():
		_sample(_rendered,world.global_transform.affine_inverse())
	_ribbon.draw(world,_rendered,_motion,dt)
	if _motion!="":
		for node in [local_trail,m.get("_trail"),m.get("_trail2")]:
			if node is MeshInstance3D and node.visible:
				node.visible=false
				_muted.append(node)

# A stock remote does not animate all the special two-handed strokes.
# Recover its mirrored wrist and blade directions from model-space samples.
# Keep both bones at their own lengths and the sword attached to its palm.
func _swing_arm(m,i:int,root:Basis,pose:Array):
	var up:Node3D=m.arms[i]
	var fore:Node3D=m.forearms[i]
	var sword:Node3D=_swords[i]
	var palm:Node3D=sword.get_parent()
	var a:=fore.global_position.distance_to(up.global_position)
	var b:=palm.global_position.distance_to(fore.global_position)
	var reach:Vector3=root*pose[0]
	var length=clampf(reach.length(),absf(a-b)+.001,a+b-.001)
	if a<.001 or b<.001 or reach.is_zero_approx():return
	reach=reach.normalized()
	var along=(a*a+length*length-b*b)/(2.*length)
	var pole=(root.z+root.y*.28+root.x*(.42*i-.21)).slide(reach).normalized()
	if pole.is_zero_approx():pole=root.x.slide(reach).normalized()
	var elbow=reach*along+pole*sqrt(maxf(0.,a*a-along*along))
	var aim=(fore.global_position-up.global_position).normalized()
	_rotate(up,Basis(Quaternion(aim,elbow.normalized())))
	aim=(palm.global_position-fore.global_position).normalized()
	_rotate(fore,Basis(Quaternion(aim,(reach*length-elbow).normalized())))
	aim=(sword.to_global(TIP)-sword.global_position).normalized()
	_rotate(palm,Basis(Quaternion(aim,(root*pose[1]).normalized())))

# Align the tip of the curved 79, not just the blade's +Y. Its thin edge is -Z.
func _cut_frame(dir:Vector3,back:Vector3)->Basis:
	var y=dir.normalized()
	var x=y.cross(back).normalized()
	return Basis(x,y,x.cross(y))*Basis(Vector3.RIGHT,CHORD)

func _spread(m,i:int,root:Basis,blend:float,quad:bool,action:String,u:float):
	var sword=_swords[i]
	var palm=sword.get_parent()
	var up:Node3D=m.arms[i]
	var fore:Node3D=m.forearms[i]
	var side:=float(2*i-1)
	# Work down the existing shoulder, elbow and wrist chain. All bone lengths
	# and the handle's local grip transform stay fixed.
	var tilt:float=-PI*.25 if quad else 0.
	var lead:=0.
	if action=="dash":
		var k=sin(PI*clampf(u,0.,1.))
		lead=-.58*k
		tilt+=.42*k
	var target=root*Vector3(side*cos(tilt),sin(tilt),lead).normalized()
	var desired=_cut_frame(target,root.z)
	# The two stock hand grips have different wrist-to-hilt offsets. Solve
	# for the wrist at each mirrored grip, with the elbow bending aft.
	var goal=root*Vector3(5.46*side,-1.82 if quad else -.74,-1.28)
	var wrist=goal-desired*sword.global_basis.orthonormalized().inverse()*(sword.global_position-palm.global_position)
	var reach=wrist.normalized()
	var a=fore.global_position.distance_to(up.global_position)
	var b=palm.global_position.distance_to(fore.global_position)
	var length=clampf(wrist.length(),absf(a-b)+.001,a+b-.001)
	var along=(a*a+length*length-b*b)/(2.*length)
	var pole=(root.z+root.y*.28).slide(reach).normalized()
	var elbow=reach*along+pole*sqrt(maxf(0.,a*a-along*along))
	var aim=(fore.global_position-up.global_position).normalized()
	_rotate(up,Basis(Quaternion.IDENTITY.slerp(Quaternion(aim,elbow.normalized()),blend)))
	aim=(palm.global_position-fore.global_position).normalized()
	_rotate(fore,Basis(Quaternion.IDENTITY.slerp(Quaternion(aim,(wrist-elbow).normalized()),blend)))
	var rel=desired*sword.global_basis.orthonormalized().inverse()
	_rotate(palm,Basis(Quaternion.IDENTITY.slerp(rel.get_rotation_quaternion(),blend)))

func _rack(m,i:int,root:Basis,blend:float,action:String,u:float):
	var mount:Node3D=m.style_state.v3_pint[i].link
	var sword:Node3D=_swords[i+2]
	var side:=float(2*i-1)
	var up:=PI*.25
	var sweep:=0.
	var swing:=0.
	var roll:=0.
	if _rear_combo:
		# The two strokes lie inside the native dual finisher's cutting windows.
		# Turn towards local +Z, then cut down past the jump units.
		var t=clampf(u-.035*i,0.,1.)
		swing=smoothstep(.18,.63,t)*(1.-smoothstep(.66,.99,t))
		sweep=-(.44+1.05*smoothstep(.08,.57,t)*(1.-smoothstep(.72,1.,t)))
		up=.69-1.69*swing
		roll=.44*swing
	elif action in ["dash","skill"]:
		# A short wind-up, left/right scissoring cut, then a slower recovery.
		var t=clampf((u-.09*i)/.91,0.,1.)
		swing=smoothstep(.08,.56,t)*(1.-smoothstep(.56,1.,t))
		up+=.19*sin(PI*smoothstep(0.,.2,t))-.76*swing
		sweep=.995*sin(PI*smoothstep(.10,.85,t))
		roll=.56*swing
	elif action=="spin":
		swing=sin(PI*clampf(1.65*u,0.,.5))*(1.-smoothstep(.84,1.,u))
		up=lerpf(up,.09*side,swing)
		sweep=.27*swing
		roll=.38*swing
	# The stock pin stays on the back plate. Extend the support up and aft
	# before turning its clamp. Retraction reverses those phases.
	var saddle:Node3D=m.style_state.v3_pint[i].slide
	var torso=m.torso.global_basis.orthonormalized()
	var local=saddle.position
	var goal=torso.z*1.95+root.y*(2.3+3.1*swing)+root.x*side*(.87+roll)
	if _rear_combo:
		goal=root.z*(3.1+2.9*swing)+root.y*(2.45-2.1*swing)+root.x*side*(.88+roll)
	elif action=="skill":goal+=root.y*1.2
	# During the ground pivot the torso rolls down towards a jump unit.
	# Raise the carriage and pull the arms inboard during that roll.
	if _ground_turn:goal+=swing*(root.y*2.55-root.x*side*.82-torso.z*.12)
	# The original downward stow intersects the J-20 jump units. With
	# both hands occupied, park the two rear blades upright, close together.
	var folded=torso.z*2.05+root.y*1.28+root.x*.27*side
	var offset=folded.lerp(goal,smoothstep(0.,.84,blend))
	var dir=local.normalized()
	var aim=mount.global_basis*dir
	_rotate(mount,Basis(Quaternion(aim.normalized(),offset.normalized())))
	# Lengthen only the slider axis, preserving its cross-section, fixed
	# pin and the scale of every other part including both swords.
	var k=(offset.length()/local.length()-1.)/1.58
	var stretch=Basis(Vector3.RIGHT+dir*dir.x*k,Vector3.UP+dir*dir.y*k,Vector3.BACK+dir*dir.z*k)
	for body in mount.get_children():
		if body is MeshInstance3D:_transform(body,mount.global_transform*Transform3D(stretch,local*.29*k)*body.transform)
	var dst=root*Vector3(side*cos(up)*cos(sweep),sin(up),-cos(up)*sin(sweep))
	var flip=Basis(Vector3.RIGHT,PI)
	var park=_cut_frame(root*Vector3(.10*side,.94,.38),root.z)
	var cut=_cut_frame(dst,root.z)
	var frame=park.slerp(cut,smoothstep(.18,1.,blend))*flip
	_transform(saddle,Transform3D(frame,mount.global_position+offset))
	_transform(sword,saddle.global_transform*Transform3D(flip.scaled_local(sword.basis.get_scale()),Vector3(.01*side,-1.78,.1)))
