extends Node3D
## Cockpit-space rig. No gameplay bindings. Public side index is 0 left, 1 right.
signal contact(side:int, control:String)
signal released(side:int, control:String)
const BASE="res://assets/cockpit/"
const EYE=Vector3(0,0,.2)
const SIDES=["l","r"]
const CAPS=["trigger"]
## In each row the first pad is inboard. Positions are relative to the moving stick.
const THUMB_KEYS=[["zoom","reload","sa_arms","sa_pntl"],["pauto","wpn","selector","alt120"]]
const THUMB_TIME=.26
const CAP_TRAVEL=.00072
const CAP_REST=.00112 # Height of the graphite face above its tangent plane.
const GLOVE_PAD=.0034 # distance from the thumb leaf to the glove surface
## Centres (mm) and slopes on the original curved Type-92 grip, measured in the
## local thumb frame. Mirrored in X on the left. Only the seat offset differs.
const SOCKETS=[
 [Vector3(-5.25,-3.05,-4.25),Vector2(.29,.23)],
 [Vector3(5.55,-1.28,-4.25),Vector2(-.07,.24)],
 [Vector3(-5.25,-2.02,7.1),Vector2(.25,-.09)],
 [Vector3(5.55,-.42,7.1),Vector2(-.035,-.10)]
]
var thumb_queue=[[],[]]
var thumb_id=["",""]
var thumb_time=[0.,0.]
var caps={}
var pads={}
const FINGERS=["index","middle","ring","pinky","thumb"]
var mesh={}
var home={}
var sk:Skeleton3D
var rest={}
var bone={}
var pilot:Node3D
var hardware:Node3D
var sticks=[Vector2.ZERO,Vector2.ZERO]
var pedals=[0.,0.]
var aim=[Vector2.ZERO,Vector2.ZERO]
var travel=[0.,0.]
var queues=[[],[]]
var action=["",""]
var phase=[0.,0.]
var held=[false,false]
var down=[false,false]
var auto_step=true
var errors=[0.,0.]
var tips=[Vector3.ZERO,Vector3.ZERO]
var materials={}
var previous=[[],[]]
## VR (scripts/vr_rig.gd, _rig_hands): the arms after the player's own hands. vr_mode: 0 on its stick, 1 pointing (vr_xf: the
## index fingertip), 2 a fist (vr_xf: the middle of the palm); vr_xf in this node's own space, -z where the controller points.
## A hand on its stick stays there while a console key goes in (the free hand is what pressed it).
var vr_on=false
var vr_mode:Array[int]=[0,0]
var vr_xf:Array[Transform3D]=[Transform3D.IDENTITY,Transform3D.IDENTITY]
## Build once after instantiation. The root is in Type-92 model coordinates.
func setup(first_person=true, male=false):
 hardware=load(BASE+"type92_console.glb").instantiate()
 add_child(hardware)
 for mi in hardware.find_children("*","MeshInstance3D"):
  var key=String(mi.name)
  mesh[key]=mi
  home[key]=mi.transform
  var kind=key
  if key.begins_with("key_"):kind="lamps"
  if key.begins_with("line_"):kind="cradle"
  if key.get_slice("_",0) =="stick":kind="block"
  if not materials.has(kind):
   var m=StandardMaterial3D.new()
   if kind in ["liner","glow","lamps"]:
    m.vertex_color_use_as_albedo=true
    if kind!="liner":m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
   else:
    m.albedo_texture=load(BASE+"lore_"+kind+"_albedo.png")
    if kind!="cradle":
     m.normal_enabled=true
     m.normal_texture=load(BASE+"lore_"+kind+"_normal.png")
   m.roughness=.59
   materials[kind]=m
  mi.material_override=materials[kind]
  mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 _build_pads()
 pilot=load(BASE+("type92_male.glb" if male else "type92_female.glb")).instantiate()
 add_child(pilot)
 sk=pilot.find_children("*","Skeleton3D")[0]
 for i in sk.get_bone_count():
  var n=String(sk.get_bone_name(i))
  bone[n]=i
  rest[n]=sk.get_bone_global_rest(i)
 set_first_person(first_person)
 if is_inside_tree():step(0.)
 else:ready.connect(step.bind(0.),CONNECT_ONE_SHOT)
func set_first_person(fp:bool):
 for o in sk.get_children():
  if o is MeshInstance3D and o.name!="Hardsuit":o.visible=not fp
func set_stick(side:int,value:Vector2):
 aim[side]=value.limit_length(1.)
func set_pedal(side:int,value:float):
 travel[side]=clampf(value,0,1)

func _pad_part(parent:Node3D,label:String,shape:Mesh,finish:String,at:Vector3)->MeshInstance3D:
 var part=MeshInstance3D.new()
 part.name=label
 part.mesh=shape
 part.material_override=materials[finish]
 part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 parent.add_child(part)
 part.position=at
 return part

## Turn a radius/height profile (millimetres) around the button axis. Each
## sleeve blends under the original shell and has a dark recess inside its lip.
func _turned(profile:Array)->ArrayMesh:
 const SEGMENTS=32
 var st=SurfaceTool.new()
 st.begin(Mesh.PRIMITIVE_TRIANGLES)
 for row in profile.size():
  var ring=profile[row]
  st.set_color(Color(ring[2]).srgb_to_linear())
  for j in SEGMENTS:
   var angle=TAU*j/SEGMENTS
   st.add_vertex(Vector3(ring[0]*cos(angle),ring[1],ring[0]*sin(angle))*.001)
   if row==0:continue
   var a=(row-1)*SEGMENTS+j
   var b=(row-1)*SEGMENTS+(j+1)%SEGMENTS
   for v in [a,b,a+SEGMENTS,b,b+SEGMENTS,a+SEGMENTS]:st.add_index(v)
 st.generate_normals()
 return st.commit()

func _build_pads():
 # All finishes participate in the cockpit's retinal fade.
 var graphite=StandardMaterial3D.new()
 graphite.vertex_color_use_as_albedo=true
 graphite.roughness=.48
 graphite.metallic=.23
 materials["graphite"]=graphite
 var colours={"teal":"54d6ca","gold":"ffb251","steel":"b6cee4","red":"ee7054"}
 for kind in colours:
  var surface=StandardMaterial3D.new()
  surface.albedo_color=Color(colours[kind])
  surface.roughness=.42
  surface.emission_enabled=true
  surface.emission=surface.albedo_color
  surface.emission_energy_multiplier=.62
  materials[kind]=surface
 var socket=_turned([
  [4.96,-2.2,"141a23"],[4.91,-.3,"1b212a"],[4.70,.36,"222b34"],
  [4.48,.65,"42505d"],[4.26,.70,"62717c"],[4.09,.59,"202832"],
  [3.98,.29,"070b10"],[3.94,-.25,"05080c"],[.01,-.25,"05080c"]])
 var key=_turned([
  [3.76,-1.45,"0b1016"],[3.76,-.33,"19212b"],[3.63,-.13,"424e5c"],
  [3.37,.02,"617080"],[3.12,.04,"3d4956"],[2.75,0.,"33404d"],[.01,0.,"303d48"]])
 # The colour is a narrow flush inlay. It travels with the key, not the bezel.
 var mark=CapsuleMesh.new()
 mark.radius=.0007
 mark.height=.00435
 mark.radial_segments=12
 mark.rings=4
 var finishes=["teal","gold","steel","red"]
 for i in 2:
  var s=2*i-1
  var holder=Node3D.new()
  holder.name="ThumbPad"
  mesh["stick_"+SIDES[i]].add_child(holder)
  holder.transform=Transform3D(Basis(Vector3.RIGHT,atan2(.661438,.75)),Vector3(s*.242,-.426-i*.00075,-.245))
  for n in 4:
   var id=THUMB_KEYS[i][n]
   var p:Vector3=SOCKETS[n][0]*Vector3(s,1,1)*.001
   var slope:Vector2=SOCKETS[n][1]
   var axis=Vector3(-s*slope.x,1,-slope.y).normalized()
   var seat=_pad_part(holder,id+"_rim",socket,"graphite",p)
   seat.basis=Basis(Quaternion(Vector3.UP,axis))
   var button=_pad_part(seat,id,key,"graphite",Vector3.UP*CAP_REST)
   var stripe=_pad_part(button,id+"_mark",mark,finishes[n],Vector3(0,-.00044,-.00035))
   stripe.rotation.z=PI/2.
   caps[id]=button
   pads[id]=holder.transform*seat.transform

## The thumb and index can press together. Deck reaches use the entire hand.
func tap_thumb(i:int,id:String)->bool:
 if i<0 or i>1 or id not in THUMB_KEYS[i] or thumb_queue[i].size()>=2:return false
 if action[i].begins_with("k") or (not queues[i].is_empty() and queues[i][0][0]!="trigger"):return false
 thumb_queue[i].append(id)
 return true

func _thumb_step(i:int,dt:float):
 if thumb_id[i]=="" and not thumb_queue[i].is_empty():
  thumb_id[i]=thumb_queue[i].pop_front()
  thumb_time[i]=0.
 var id=thumb_id[i]
 if id=="":return
 var t=minf(1.,thumb_time[i]+dt/THUMB_TIME)
 thumb_time[i]=t
 var depth=smoothstep(.33,.45,t)*(1.-smoothstep(.55,.67,t))
 caps[id].position.y=CAP_REST-CAP_TRAVEL*depth

## k0..k9 run from the far pair toward the elbow, inboard then outboard.
## A held control blocks its own hand until release. The other hand is independent.
func press(side:int,id:String,hold=false)->bool:
 if side<0 or side>1 or not (id in CAPS or (id.length()==2 and id[0]=="k" and id[1].is_valid_int())):return false
 if queues[side].size()>=12:return false
 queues[side].append([id,hold])
 return true
func release(side:int):
 held[side]=false
 for q in queues[side]:q[1]=false
func reset():
 for i in 2:
  if thumb_id[i]!="":
   caps[thumb_id[i]].position.y=CAP_REST
   if thumb_time[i]>=.45 and thumb_time[i]<.67:released.emit(i,thumb_id[i])
  thumb_queue[i].clear()
  thumb_id[i]=""
  thumb_time[i]=0.
  if down[i]:released.emit(i,action[i])
  queues[i].clear()
  action[i]=""
  held[i]=false
  down[i]=false
  phase[i]=0.
  sticks[i]=Vector2.ZERO
  pedals[i]=0.
  set_stick(i,Vector2.ZERO)
  set_pedal(i,0.)
 step(0.)
func _process(dt):
 if auto_step and sk:step(dt)
func step(dt:float):
 for i in 2:
  var k=1.-exp(-14.*dt)
  sticks[i]=sticks[i].lerp(aim[i],k)
  pedals[i]=lerpf(pedals[i],travel[i],k)
  if sticks[i].distance_squared_to(aim[i])<1e-9:sticks[i]=aim[i]
  if absf(pedals[i]-travel[i])<.00003:pedals[i]=travel[i]
  var thumb_before=thumb_time[i]
  _thumb_step(i,dt)
  if action[i]=="" and not queues[i].is_empty() and (thumb_id[i]=="" or queues[i][0][0]=="trigger"):
   var q=queues[i].pop_front()
   action[i]=q[0]
   held[i]=q[1]
   phase[i]=0.
  var id=action[i]
  var before=phase[i]
  if id!="":
   phase[i]=minf(.5 if held[i] else 1.,phase[i]+dt/(.87 if id.begins_with("k") else .39))
   if phase[i]>=1.:
    action[i]=""
  var t=phase[i]
  var reach=smoothstep(.055,.412,t)*(1.-smoothstep(.588,.945,t))
  var depth=smoothstep(.404,.475,t)*(1.-smoothstep(.525,.596,t))
  var state=[sticks[i],pedals[i],id,t,thumb_id[i],thumb_time[i]]
  if vr_on:
   state.append(vr_mode[i])
   if vr_mode[i]!=0:state.append(vr_xf[i])
  if state!=previous[i]:
   _pose(i,id,reach,depth,t)
   previous[i]=state
  if thumb_before<.45 and thumb_time[i]>=.45:contact.emit(i,thumb_id[i])
  if thumb_before<.67 and thumb_time[i]>=.67:released.emit(i,thumb_id[i])
  if thumb_time[i]>=1.:
   thumb_id[i]=""
   thumb_time[i]=0.
  if before<.475 and t>=.475:
   down[i]=true
   contact.emit(i,id)
  if down[i] and t>=.596:
   down[i]=false
   released.emit(i,id)
  if t>=1.:phase[i]=0.
func loc(n:String)->Vector3:return rest[n].origin
func rotate_part(n:String,rot:Basis):
 var j=bone[n]
 var p=sk.get_bone_parent(j)
 var basis=sk.get_bone_global_pose(p).basis.inverse()*rot*rest[n].basis
 sk.set_bone_pose_rotation(j,basis.orthonormalized().get_rotation_quaternion())

## Solve the three thumb links in stick space. The glove pad sits above the distal
## bone. Fold toward the palm, keeping the knuckle clear of the neighbouring caps.
func _pose_thumb(i:int,suffix:String,rot:Basis,opening:float):
 var a="thumb_01"+suffix
 var b="thumb_02"+suffix
 var c="thumb_03"+suffix
 var e="thumb_04_leaf"+suffix
 var u=loc(b)-loc(a)
 var v=loc(c)-loc(b)
 var w=loc(e)-loc(c)
 var s=2*i-1
 var target=Vector3(s*.218,-.419-i*.00075,-.228)
 var id=thumb_id[i]
 if id!="":
  var t=thumb_time[i]
  var reach=smoothstep(0.,.35,t)*(1.-smoothstep(.65,1.,t))
  var seat:Transform3D=pads[id]
  var pad=seat*Vector3(0,GLOVE_PAD+caps[id].position.y,0)
  target=target.lerp(pad,reach)+seat.basis.y*(.004*sin(PI*reach))
 var ray=target-loc(a)
 var axis=ray.normalized()
 var pole=Vector3(-s*.68,.74,.14).slide(axis).normalized()
 var normal=axis.cross(pole).normalized()
 # Keep a little bend at the last joint, then solve the remaining triangle.
 var bend=.46
 var second=sqrt(v.length_squared()+w.length_squared()+2.*v.length()*w.length()*cos(bend))
 var length=clampf(ray.length(),second-u.length()+.00001,second+u.length()-.00001)
 var proj=(u.length_squared()+length*length-second*second)/(2.*length)
 var first=axis*proj+pole*sqrt(maxf(0.,u.length_squared()-proj*proj))
 var mid=(axis*length-first).normalized().rotated(normal,atan2(w.length()*sin(bend),v.length()+w.length()*cos(bend)))
 var joints=[a,b,c]
 var original=[u,v,w]
 var desired=[first,mid,mid.rotated(normal,-bend)]
 for j in 3:
  var q=Quaternion(original[j].normalized(),desired[j].normalized())
  rotate_part(joints[j],rot*Basis(q.slerp(Quaternion.IDENTITY,opening)))
## Two-link solve with a pole from the seated rest hinge. Retain the end orientation.
func limb(a,b,c,dest:Vector3,orient:Basis):
 var root=loc(a)
 var u=loc(b)-root
 var v=loc(c)-loc(b)
 var ray=dest-root
 var length=clampf(ray.length(),absf(u.length()-v.length())+.00001,u.length()+v.length()-.00001)
 var forward=ray.normalized()
 var pole=u.slide((u+v).normalized()).slide(forward).normalized()
 var proj=(u.length_squared()-v.length_squared()+length*length)/(2.*length)
 var joint=forward*proj+pole*sqrt(maxf(0,u.length_squared()-proj*proj))
 rotate_part(a,Basis(Quaternion(u.normalized(),joint.normalized())))
 rotate_part(b,Basis(Quaternion(v.normalized(),(forward*length-joint).normalized())))
 rotate_part(c,orient)
## Joint rotations are global deltas relative to the baked seated rest pose.
func _pose(i:int,id:String,r:float,d:float,t:float):
 var s=2*i-1
 var suffix="_"+SIDES[i]
 var foot="foot"+suffix
 var pedal="pedal"+suffix
 var tilt=Basis(Vector3.RIGHT,-.153*pedals[i])
 mesh[pedal].basis=tilt
 var hinge=home[pedal].origin
 limb("thigh"+suffix,"calf"+suffix,foot,hinge+tilt*(loc(foot)-hinge),tilt)
 var pivot=Vector3(s*.264,-.534-i*.0008,-.294)
 var stick=Basis(Vector3.FORWARD,sticks[i].x*.245)*Basis(Vector3.RIGHT,-sticks[i].y*.255)
 var motion=Transform3D(stick,pivot-stick*pivot)
 mesh["stick"+suffix].transform=motion
 var up=Vector3(-s*.208,.978,0).normalized()
 var name_trigger="trigger"+suffix
 var lever:Transform3D=home[name_trigger]
 if id=="trigger":lever.basis=Basis(Vector3.RIGHT,-.23*d)
 mesh[name_trigger].transform=motion*lever
 var hand="hand"+suffix
 var tip="index_04_leaf"+suffix
 var on_key=id.begins_with("k")
 var target=Vector3.ZERO
 for j in 10:
  var k=suffix+str(j)
  var offset=Vector3.ZERO
  if id=="k"+str(j):
   var across=Vector3(s*.978,.208,0)
   offset=-up*.005*d
   target=Vector3(s*.414,-.53,-.292+.052*(j/2))+across*(.028*(2*(j%2)-1))+up*.0415+offset
  mesh["key"+k].position=offset
  mesh["line"+k].position=offset
 var grip=motion*loc(hand)
 var wrist=grip
 var rot=stick
 var release_amount=smoothstep(0.,.19,t)*(1.-smoothstep(.81,1.,t))
 if on_key:
  var endrot=Basis(Vector3.RIGHT,-.76)*Basis(Vector3.BACK,s*.95)
  rot=Basis(stick.get_rotation_quaternion().slerp(endrot.get_rotation_quaternion(),r))
  var goal=target-endrot*(loc(tip)-loc(hand))
  wrist=grip.lerp(goal,r)+Vector3(.042*s,.145,.027)*sin(PI*r)
 if vr_on:
  on_key=false
  release_amount=0.
  wrist=grip
  rot=stick
  if vr_mode[i]!=0:
   # (the seated rest hand: straight fingers, the thumb up; turned so they run where the controller points)
   var fingers=(loc(tip)-loc("index_01"+suffix)).normalized()
   rot=vr_xf[i].basis*Basis.looking_at(fingers,up).inverse()
   var held_at=loc(tip) if vr_mode[i]==1 else loc("middle_01"+suffix)-Vector3(s*.03,0,0)
   wrist=vr_xf[i].origin-rot*(held_at-loc(hand))
   on_key=vr_mode[i]==1
 limb("upperarm"+suffix,"lowerarm"+suffix,hand,wrist,rot)
 errors[i]=sk.get_bone_global_pose(bone[hand]).origin.distance_to(wrist)
 for f in FINGERS:
  if f=="thumb":
   _pose_thumb(i,suffix,rot,release_amount if on_key and not vr_on else 0.)
   continue
  var angles=[.25,1.06,1.54]
  if f=="index" and id=="trigger":angles=[.25+.11*d,1.06+.22*d,1.54+.23*d]
  var open=release_amount if on_key else 0.
  if vr_on and on_key:
   # (pointing: the index straight, the rest curled)
   for j in 3:rotate_part(f+"_0"+str(j+1)+suffix,rot*Basis(up,0. if f=="index" else s*angles[j]))
   continue
  for j in 3:
   var turn=angles[j]*(1.-open)
   if f!="index":turn+=open*[.63,1.5,1.98][j]
   rotate_part(f+"_0"+str(j+1)+suffix,rot*Basis(up,s*turn))
 tips[i]=sk.get_bone_global_pose(bone[tip]).origin
 if on_key and d>.99 and not vr_on:errors[i]=maxf(errors[i],tips[i].distance_to(target))


