extends RefCounted

## Shared by control, damage, trails and local/remote poses. Each row holds
## start, edge in, edge out, next input link and recovery end at 60 Hz.
const SINGLE := [[12.,36.,53.,55.,86.],[55.,83.,101.,104.,139.]]
const PAIRED := [[9.,25.,43.,43.,74.],[43.,49.,67.,67.,98.],[67.,72.,90.,90.,121.],
	[90.,98.,118.,118.,149.],[118.,141.,160.,189.,219.]]
const GREAT := [[9.,38.,60.,62.,101.],[62.,86.,111.,112.,151.],
	[112.,150.,172.,176.,215.],[176.,227.,246.,248.,294.]]
const POWER := [6.,7.,8.,14.]
const STAGGER := [.50,.55,.60,.85]
# The same clock drives pose, contacts, handoffs, trails and interpolation.
const SWING_RATE := 1.10
## The two-handed cuts 25% faster again (the Developer 2026-12-24: "2h sword need a buff i made it too slow"): the four-cut
## chain 3.6 -> 2.9 s to the smash. The same damage and stagger a cut.
const GREAT_RATE := SWING_RATE * 1.25
const SCISSOR := 4

## The first sword's ground move decides, as in index(): its thrust, 360 slash or step with the second still on a cut isn't the
## chain (another player's screen could be told so: index() then read past PAIRED's end, script errors every frame, NDIV-7S).
static func active(m: MechModel) -> bool:
	if m.sword_act=="ground":return m.sword_var<=3
	return m.sword2_held and m.sword2_act=="ground" and m.sword2_var<=3

static func both(m: MechModel) -> bool:
	return m.sword2_held and m.sword_act=="ground" and m.sword_var==3 and m.sword2_act=="ground" and m.sword2_var<=3

static func index(m: MechModel) -> int:
	if both(m):return SCISSOR
	return m.sword_var if m.sword_act=="ground" else m.sword2_var

static func row(m: MechModel, i: int) -> Array:
	if m.sword2_held:return PAIRED[SCISSOR if both(m) else i]
	return SINGLE[i%2] if m.sword_one_hand else GREAT[i]

static func rate(m: MechModel) -> float:
	return SWING_RATE if m.sword2_held or m.sword_one_hand else GREAT_RATE

static func clock(r: Array, u: float) -> float:
	return lerpf(r[0],r[4],clampf(u,0.,1.))

static func stroke(m: MechModel, i: int, u: float) -> int:
	var r:=row(m,i)
	var f:=clock(r,u)
	if both(m) and f>=171. and f<189.:return 2
	return 1 if f>=r[1] and f<r[2] else 0

static func damage(m: MechModel, i: int, u: float) -> float:
	if not stroke(m,i,u):return 0.
	if m.sword2_held:return 4. if both(m) or i<2 else 5.
	return [4.,4.,5.,9.][i] if m.sword_one_hand else POWER[i]

# World anchors are stored in the previous hull frame so a turn or
# floating-origin rebase doesn't drag a supporting boot.
var anchor:=Transform3D.IDENTITY
var ready_feet:=false
var previous_pose: Array=[]
var link_pose: Array=[]
var link_age:=1.
var last_key:=-1
var age:=0.
var weight:=0.
var legs_weight:=0.
var previous_base:=Vector3.INF

## AIM TILT (list item 50, the Developer 2026-12-21: the chain couldn't cut low): its keys pitched onto the aim as the old cuts were
## (SwordMoves.aimed): the blade's elevation by the aim's pitch (SwordMoves.AIM_PITCH), the fists down / up with it (AIM_DROP, out by
## AIM_REACH); aimed low the hips sink (AIM_SINK) and the chest goes over (AIM_LEAN). The same keys, no new ones. The aim is the model's
## own (the player's blade aim; another player's as sent), eased (TILT_RATE) so a flick of the mouse doesn't snap the blade.
const AIM_SINK := 0.02  # m the hips drop per degree of aim down
const AIM_LEAN := 0.2  # degrees the chest goes over per degree of aim down
const TILT_RATE := 240.0  # degrees a second
const TILT_LOW := SwordMoves.MAX_DOWN  # (pitched down, never past the old cuts' floor: -86 buried the tip 6 m in the ground)
const TILT_HIGH := 120.0  # (pitched up, never laid back further than the overhead's wind-up)
var tilt := 0.0
var dip := 0.0  # the airborne body's follow-through, independent of the flight path

static func aim_tilt(m: MechModel) -> float:
	var pitch := m.aim.x
	if Game.sword != null and Game.sword.model == m:
		pitch = Game.sword.jump_slash_pitch(pitch)
	return clampf(rad_to_deg(pitch), SwordMoves.AIM_PITCH.x, SwordMoves.AIM_PITCH.y)

## A key's blade elevation (degrees) pitched by t.
static func tilted(e: float, t: float) -> float:
	return clampf(e + t, minf(e, TILT_LOW), maxf(e, TILT_HIGH))

## The body's keys (drop k[2], lean k[6]) and, one sword, its grip (k[9], k[10]) and elevation (k[12]) pitched by tilt.
func tilt_keys(k: Array, one_sword: bool) -> void:
	if tilt < 0.:
		k[2] += -tilt * AIM_SINK
		k[6] += -tilt * AIM_LEAN
	if one_sword:
		k[9] += tilt * SwordMoves.AIM_DROP
		k[10] -= absf(tilt) * SwordMoves.AIM_REACH
		k[12] = tilted(k[12], tilt)

func ground_legs(m:MechModel, dt:float, k:Array, f:float, heavy:bool):
	var basis:=Basis(Vector3.UP,m.global_basis.get_euler().y)
	var base:=m.global_position+Game.origin
	var to_world:=Transform3D(basis,base)
	var delta:=Vector3.ZERO if not previous_base.is_finite() else base-previous_base
	previous_base=base
	var v:=delta/maxf(.001,dt)
	if is_instance_valid(Game.player) and is_instance_valid(Game.sword) and Game.sword.model==m:v=Game.player.vel
	v.y=0.
	if delta.length()>6. or dt>.12:
		ready_feet=false
		legs_weight=0.
	var free:=m.sliding or v.length()>16. or m.throttle>.4 or (m.broken & 48)!=0 or not m.grounded
	legs_weight=move_toward(legs_weight,0. if free else 1.,dt*9.)
	if legs_weight<=0.:
		ready_feet=false
		return
	if not ready_feet:
		planted.clear()
		last_foot=-1
		airborne=-1
		rest_time=0.
		phase=0.
		feet_yaw=[.15,-.26]
		walking=0.
		ready_feet=true
	else:
		var shift:=to_world.affine_inverse()*anchor
		var turn:=shift.basis.get_euler().y
		for i in 2:
			planted[i]=shift*planted[i]
			feet_yaw[i]+=turn
		if airborne>=0:
			takeoff=shift*takeoff
			landing=shift*landing
			old_yaw+=turn
			new_yaw+=turn
	anchor=to_world
	advance_boot=heavy and f>=128. and f<268.
	var goals:=soles(m,dt,basis.inverse()*v)
	for i in 2:
		goals[i]=Transform3D(basis,m.global_position)*goals[i]
		var pt:=goals[i].origin
		var y:=m.global_position.y
		if m.ground_fn.is_valid():
			var floor_y:=float(m.ground_fn.call(pt.x,pt.z))
			if absf(floor_y-y)<6.: y=floor_y
		goals[i].origin.y+=y-m.global_position.y+m._ankle+m.FOOT_CLEAR-SOLE
	lower(m,goals,k)

func joints(m:MechModel)->Array:
	return [m.hips,m.legs[0],m.shins[0],m.feet[0],m.legs[1],m.shins[1],m.feet[1],
		m.torso,m.head,m.arms[0],m.forearms[0],m.rifles[0],m.arms[1],m.forearms[1],m.rifles[1]]

func pose(m:MechModel,dt:float)->bool:
	var ok:=active(m) and m.sword_held and not m.fallen and m.stance<.3 and m.kneel<.01 and m._ram_w<.01
	if not ok:
		ready_feet=false
		previous_base=Vector3.INF
		dip=0.
		age=0.
		legs_weight=0.
		last_key=-1
		if weight<=0. or previous_pose.is_empty():return false
		if m.fallen or not m.sword_held or m.sword_act not in ["","guard","parry"]:
			weight=0.
			return false
		weight=move_toward(weight,0.,dt*10.)
		var nodes:=joints(m)
		for i in range(7,nodes.size()):
			nodes[i].transform=nodes[i].transform.interpolate_with(previous_pose[i],weight)
		return true
	var nodes:=joints(m)
	var raw: Array=[]
	for node in nodes:raw.append(node.transform)
	var idx:=index(m)
	var r:=row(m,idx)
	var right:=m.sword_act=="ground"
	var f:=clock(r,m.sword_u if right else m.sword2_u)
	var heavy:=not m.sword_one_hand and not m.sword2_held
	var key_id:=(m.sword_seq*8+m.sword2_seq)*10+idx
	if last_key!=key_id:
		link_pose=previous_pose if last_key>=0 else []
		link_age=0.
		last_key=key_id
	link_age+=dt
	age+=dt
	var k:Array
	var lead:=m.sword_hand
	if m.sword2_held:
		lead=m.sword2_var-2 if idx==SCISSOR else (int(right) ^ (idx%2))
		k=paired(BODY,idx,f)
	elif heavy:
		k=sample(GREAT_KEYS,minf(f,r[3]+1.) if idx<3 else f)
	else:
		k=sample(SINGLE_KEYS,minf(f,56.) if idx%2==0 else f)
	var aim_now:=aim_tilt(m)
	tilt=aim_now if age<=dt+.0001 else move_toward(tilt,aim_now,TILT_RATE*dt)
	tilt_keys(k,not m.sword2_held)
	# Follow the low edge with the shoulders. The lead-in keeps the
	# wind-up high and the linked reverse cut carries the same weight.
	var low := 0.0
	if not m.grounded and tilt < -30.0:
		var local: bool = Game.sword != null and Game.sword.model == m
		if (local and Game.sword.low_cut_active()) or (not local and m.sword_play):
			low = smoothstep(30.0, 56.0, -tilt) * smoothstep(r[1]-15.0, r[1]+3.0, f)
	dip = move_toward(dip, low, dt * 5.5)
	if dip > 0.0:
		k[6] += minf(20.0, maxf(0.0, 48.0-k[6])) * dip
	if lead==0 and not heavy:
		for i in [1,4,5,7]: k[i]=-k[i]
	if m.grounded:
		ground_legs(m,dt,k,f,heavy)
	else:
		# Keep the jump rig from the hips down. Never raycast or drag
		# the boots towards a stale world anchor while flying.
		ready_feet=false
		previous_base=Vector3.INF
		legs_weight=0.
		contacts=[false,false]
	var b:=Basis.from_euler(Vector3(-k[6],k[5],k[7])*(PI/180.))
	m.torso.basis=m.hips.basis.inverse()*b
	var face:float=k[5]+clampf(-k[5],-43.,43.) if heavy else k[5]*.075
	m.head.basis=b.inverse()*Basis.from_euler(Vector3(-.065,deg_to_rad(face),0.))
	if m.sword2_held:
		arm(m,lead,b,paired(FIRST,idx,f))
		# During a counter the base guard still owns the right arm.
		if m.sword_act != "guard":
			arm(m,1-lead,b,paired(SECOND,idx,f))
	elif heavy:
		great(m,k,b,idx,f)
	else:
		single(m,k,b,lead)
	var finish:float=r[3] if (heavy and idx<3) or (not heavy and not m.sword2_held and idx%2==0) else r[4]-14.
	weight=smoothstep(0.,.145,age)*(1.-smoothstep(finish,r[4],f))
	previous_pose=[]
	for i in nodes.size():
		var goal:Transform3D=nodes[i].transform
		if not link_pose.is_empty() and link_age<.085 and i>=7:
			goal=link_pose[i].interpolate_with(goal,smoothstep(0.,.085,link_age))
		previous_pose.append(goal)
		var w:=weight*legs_weight if i<7 else weight
		if w<1.:nodes[i].transform=raw[i].interpolate_with(goal,w)
	# Keep the jump leg pose. Shift its visual anchor only within the
	# space under the boots, leaving the simulation and camera alone.
	if dip > 0.0 and not m.grounded and m.ground_fn.is_valid():
		var at := m.global_position
		var clearance := at.y - float(m.ground_fn.call(at.x, at.z))
		m.hips.position.y -= clampf(clearance - 0.8, 0.0, 1.85) * dip * weight
	return true



# Flat test range. Only the airborne boot may acquire a new target.
const SOLE := 2.000
var planted: Array[Vector3] = []
var contacts := [true,true]
var airborne := -1
var phase := 0.0
var rest_time := 0.0
var period := 0.0
var takeoff := Vector3.ZERO
var landing := Vector3.ZERO
var feet_yaw := [0.15,-0.26]
var last_foot := -1
var support := 0.0
var walking := 0.0
var lift := 0.0
var footfalls := 0
var horizontal := Vector3.ZERO
var stance_error := 0.0
var old_yaw := 0.0
var new_yaw := 0.0

var advance_boot:=false

func boot(i:int,wide:bool) -> Vector3:
	var sd:=1.0 if i==1 else -1.0
	if i==0 and wide and advance_boot:return Vector3(-3.12,SOLE,-3.56)
	return Vector3(sd*(2.78 if wide else 2.15), SOLE,sd*(1.90 if wide else 0.0))

func moving_boot(i:int,side:float)->Vector3:
	var sd:=1.0 if i==1 else -1.0
	return boot(i,false)+Vector3(sd*0.67*side,0.,sd*0.29*side)

func soles(m:MechModel, dt:float, velocity:Vector3)->Array[Transform3D]:
	var base:=Vector3.ZERO
	var v:=Vector3(velocity.x,0.0,velocity.z)
	var speed:=v.length()
	var forward:=v.normalized()
	var side:=absf(forward.x)
	var start:=speed>(0.45 if last_foot>=0 else 3.6)
	if planted.is_empty():
		planted=[base+boot(0,true),base+boot(1,true)]
	rest_time-=dt
	walking=move_toward(walking,clampf(speed/9.,0.,1.),dt*5.)
	if airborne==-1 and rest_time<=0.0:
		var selected:=-1
		if start:
			selected=1-last_foot
			if last_foot<0 or forward.dot(horizontal)<0.4:
				selected=(1 if forward.x>0 else 0) if side>0.65 else (1 if forward.z<0 else 0)
			horizontal=forward
		elif speed<0.04:
			var gap:=0.76
			for i in 2:
				var dist:=planted[i].distance_to(base+boot(i,true))
				if dist>gap or absf(feet_yaw[i])>.78:
					selected=i
					gap=dist
			if selected==-1: last_foot=-1
		if selected>=0:
			airborne=selected
			takeoff=planted[airborne]
			old_yaw=feet_yaw[airborne]
			new_yaw=(-1. if airborne==1 else 1.)*(0.095 if start else (0.26 if airborne==1 else 0.15))
			phase=0.
			period=lerpf(0.295,0.193,side) if start else 0.265
			var lead:=velocity.limit_length(13.)*(period*1.53+0.025)
			landing=base+(moving_boot(airborne,side) if start else boot(airborne,true))+lead
	if airborne>=0:
		phase=minf(1.,phase+dt/period)
		var step:=smoothstep(0.,1.,phase)
		# Follow the pilot's acceleration early in the step. Commit to touchdown.
		if phase<0.76 and start:
			var goal:=base+moving_boot(airborne,side)+v*(period*(1.57-phase)+0.027)
			landing=landing.lerp(goal,(1.-exp(-31.*dt))*(1.-smoothstep(0.52,0.76,phase)))
		# Maintain a clear lane between the boots even when the first side
		# step started from rest and the pilot is still accelerating.
		if airborne==0:landing.x=minf(landing.x,planted[1].x-2.71)
		else:landing.x=maxf(landing.x,planted[0].x+2.71)
		landing.y=base.y+SOLE
		planted[airborne]=takeoff.lerp(landing,step)
		feet_yaw[airborne]=lerp_angle(old_yaw,new_yaw,step)
		if phase>=1.0:
			last_foot=airborne
			airborne=-1
			footfalls+=1
			rest_time=0.035
	var result:Array[Transform3D]=[]
	lift=0.
	var transfer:=0.
	for i in 2:
		var origin:=planted[i]
		var rot:=Basis(Vector3.UP,feet_yaw[i])
		contacts[i]=i!=airborne
		if i==airborne:
			var height:=sin(PI*phase)
			var roll:=-0.19*sin(TAU*phase)*height*horizontal.dot(Vector3.FORWARD)
			lift=height*height*clampf(takeoff.distance_to(landing)*0.17,0.53,1.4)
			origin.y+=lift+absf(sin(roll))*2.83
			rot*=Basis(Vector3.RIGHT,roll)
			transfer=(1.0 if i==0 else -1.0)*height
		result.append(Transform3D(rot,origin))
	support=lerpf(support,transfer,1.0-exp(-dt*18.))
	return result


func lower(m:MechModel, goal:Array[Transform3D], k:Array)->void:
	var load_scale:=1.-walking*0.54
	var shift:=float(k[1])*1.16*load_scale+support*0.44
	var drop:=float(k[2])*(1.24-walking*0.43)
	m.hips.position=Vector3(shift,m._hip_h-.75-drop+0.19*lift-0.31*walking,(float(k[3]))*load_scale*1.19)
	m.hips.basis=Basis.from_euler(Vector3(0.,deg_to_rad(float(k[4])*(1.-0.38*walking)+support*3.5),deg_to_rad(-shift*2.5)))
	# Lower the pelvis before an extended knee could drag the supporting foot.
	var ceiling := m.hips.global_position.y
	for i in 2:
		var a:=m.legs[i].global_position
		var b:=goal[i].origin
		var horiz:=Vector2(a.x-b.x,a.z-b.z)
		var span:=m._thigh+m._shin-0.13
		ceiling=minf(ceiling,m.hips.global_position.y+b.y+sqrt(maxf(0.,span*span-horiz.length_squared()))-a.y)
	m.hips.position.y+=ceiling-m.hips.global_position.y
	stance_error=0.
	for i in 2:
		m.legs[i].global_basis=goal[i].basis
		m.shins[i].basis=Basis.IDENTITY
		m._cut_ankle(i,goal[i])
		stance_error=maxf(stance_error,m.feet[i].global_position.distance_to(goal[i].origin))


# Right Type-79. Frames at 60 fps. Motion is evaluated continuously.
# frame | lateral load, drop, fore/aft, hip turn | chest turn, lean, bank
#       | grip in chest | blade heading, elevation, edge roll | gun pull
const SINGLE_KEYS := [
[  0,  0.00,0.00, 0.00,  0,    6, 4,  0,   3.10,1.34,-4.30,     8, 26,  19,  0.0],
[ 12,  0.00,0.00, 0.00,  0,    6, 4,  0,   3.10,1.34,-4.30,     8, 26,  19,  0.0],
[ 22,  0.42,0.37, 0.42, -9,  -18, 2,  4,   3.95,2.65,-3.93,   -32, 43,  39,  0.3],
[ 31,  0.70,0.65, 0.73,-15,  -34, 1,  6,   4.28,4.37,-3.34,   -73, 39,  54,  0.6],
[ 35,  0.49,0.70, 0.50, -7,  -30, 3,  6,   4.40,4.64,-3.57,   -79, 36,  59,  0.7],
[ 40, -0.12,0.39,-0.31,  9,   -2, 7,  2,   4.03,3.59,-5.55,   -43, 20,  60,  0.9],
[ 44, -0.50,0.57,-0.63, 16,   26,11, -4,   2.70,2.70,-6.08,    13, -4,  62,  1.0],
[ 49, -0.74,0.98,-0.86, 19,   47,15, -8,   1.23,1.23,-5.32,    76,-30,  59,  1.0],
[ 54, -0.81,1.09,-0.89, 18,   53,14, -8,   0.91,0.81,-4.26,    97,-32,  52,  1.0],
[ 60, -0.73,0.94,-0.82, 16,   51,11, -6,   1.04,1.22,-4.03,    94,-22,  32,  0.9],
[ 70, -0.53,0.38,-0.55, 14,   45, 5, -4,   1.06,3.10,-4.50,    71, 18, -14,  0.9],
[ 78, -0.68,0.51,-0.45, 17,   51, 3, -7,   1.34,4.54,-4.02,    80, 40, -51,  1.0],
[ 82, -0.46,0.64,-0.37,  9,   48, 5, -6,   1.26,4.66,-4.20,    84, 38, -57,  1.0],
[ 87,  0.11,0.33,-0.36, -5,   26, 8, -3,   2.03,3.55,-5.84,    52, 23, -61,  0.9],
[ 91,  0.50,0.46,-0.24,-13,    0,11,  2,   3.22,2.43,-6.00,    -5, -4, -63,  0.7],
[ 96,  0.76,0.89, 0.05,-18,  -30,13,  7,   4.73,1.06,-5.15,   -75,-30, -59,  0.4],
[102,  0.84,1.01, 0.38,-17,  -39,11,  8,   5.41,0.78,-3.88,  -100,-31, -48,  0.35],
[111,  0.66,0.78, 0.49,-13,  -33, 8,  6,   5.18,0.66,-3.65,   -88,-20, -33,  0.30],
[125,  0.16,0.19, 0.16, -3,   -5, 4,  2,   3.77,1.01,-4.55,   -26,  8,  -3,  0.12],
[139,  0.00,0.00, 0.00,  0,    6, 4,  0,   3.10,1.34,-4.30,     8, 26,  19,  0.0],
[160,  0.00,0.00, 0.00,  0,    6, 4,  0,   3.10,1.34,-4.30,     8, 26,  19,  0.0]
]



# Ground two-handed Type-79. Times in frames at 60 Hz.
# t / hip load, compression, fore-aft, pelvis yaw / chest yaw, lean, bank
# / hilt in chest space / blade heading, elevation and edge roll in pilot space.
const GREAT_KEYS:=[
[0,.02,.12,.04,-3,-4,5,0, .80,1.13,-4.44,-15,22,6],
[9,.02,.12,.04,-3,-4,5,0, .80,1.13,-4.44,-15,22,6],
# Coil low. Hips change direction six frames before the blade.
[18,.34,.45,.40,-13,-21,5,3, 1.16,1.95,-4.19,-32,30,31],
[28,.82,.77,.86,-24,-49,0,6, 1.74,3.48,-3.97,-80,30,57],
[34,.95,1.07,.91,-22,-58,2,8, 1.93,3.84,-3.80,-109,25,69],
[38,.71,1.13,.54,-8,-55,5,7, 1.96,3.83,-3.99,-114,23,71],
[43,.01,.69,-.36,13,-25,9,3, 1.65,3.27,-5.45,-72,16,72],
[48,-.69,.64,-1.02,23,16,12,-4, .59,2.46,-6.63,10,-4,71],
[51,-.84,.86,-1.17,25,35,14,-7, -.18,1.75,-6.25,46,-15,70],
[57,-.97,1.19,-1.18,24,58,17,-9, -1.06,.84,-5.03,107,-26,70],
[63,-.91,1.25,-1.01,20,62,16,-8, -1.39,.55,-4.32,125,-27,57],
# Bring the pommel in and roll the edge under, then drive up across the front.
[70,-.72,.91,-.67,16,55,11,-6, -1.16,.74,-4.18,113,-22,18],
[78,-.76,.98,-.59,18,50,9,-4, -1.16,.48,-4.18,98,-14,-55],
[84,-.89,1.25,-.69,14,56,12,-4, -1.49,.09,-4.21,108,-15,-103],
[89,-.49,1.29,-.67,-3,43,14,-3, -1.51,.02,-4.88,93,-12,-109],
[94,.08,.95,-.69,-16,14,11,1, -.76,.82,-6.10,43,-3,-109],
[98,.61,.57,-.57,-23,-18,7,3, .44,1.95,-6.44,-13,8,-111],
[104,.91,.26,.04,-24,-47,2,5, 1.56,3.49,-5.14,-83,29,-112],
[112,.86,.42,.62,-19,-57,-3,7, 1.97,4.27,-3.73,-123,41,-99],
# Let the mass travel behind the shoulder. Sink into the rear leg, plant and pull.
[119,.71,.68,.83,-16,-52,0,6, 1.76,4.54,-3.73,-134,46,-65],
[129,.87,.92,.97,-23,-49,2,5, 1.74,4.72,-3.69,-151,29,-14],
[138,1.08,1.19,1.09,-28,-58,2,9, 1.96,4.77,-3.56,-159,18,18],
[144,.98,1.34,.96,-16,-63,4,10, 2.08,4.90,-3.45,-154,21,44],
[149,.48,1.08,.21,4,-55,6,9, 2.09,5.12,-3.87,-126,38,71],
[154,-.37,.57,-.88,20,-30,9,4, 1.84,4.61,-5.40,-75,34,67],
[160,-.91,.87,-1.50,27,13,17,-5, .60,2.98,-6.76,9,-3,57],
[163,-1.02,1.23,-1.66,28,33,21,-9, -.19,2.18,-6.43,44,-22,55],
[169,-1.10,1.61,-1.78,26,56,23,-11, -.93,.92,-5.48,98,-37,63],
[176,-1.03,1.56,-1.57,21,65,19,-9, -1.40,.54,-4.71,119,-36,54],
# Lift from the left, let the point fall behind the crown, chop through centre.
[184,-.77,1.16,-1.05,17,59,13,-5, -1.27,.87,-4.23,109,-27,40],
[194,-.37,.76,-.37,8,39,7,-3, -1.09,2.68,-4.12,73,5,24],
[204,.10,.66,.44,-7,9,1,-2, -.38,4.15,-4.00,27,53,11],
[215,.48,.33,.81,-7,-7,-6,2, .37,5.96,-3.21,-5,99,-4],
[221,.43,.32,.90,-4,-6,-10,2, .52,6.56,-2.63,-7,119,-6],
[225,.28,.49,.62,0,-5,-7,1, .51,6.71,-2.70,-6,120,-5],
[231,-.18,.60,-.31,4,-3,3,0, .37,6.35,-4.04,-3,96,-3],
[236,-.43,.72,-1.06,7,1,11,-2, .21,4.92,-5.73,0,51,0],
[241,-.60,1.20,-1.56,8,3,21,-2, .16,3.02,-6.31,2,-7,1],
[247,-.72,1.80,-1.82,8,4,31,-3, .16,1.02,-5.56,3,-67,1],
[252,-.72,1.88,-1.81,7,4,32,-3, .16,.88,-5.38,3,-68,0],
[258,-.66,1.62,-1.59,7,4,27,-3, .16,1.14,-5.42,3,-59,0],
[268,-.50,1.28,-1.20,5,4,19,-2, .19,1.47,-5.07,2,-44,0],
[280,-.09,.60,-.23,-1,0,11,0, .45,1.83,-4.89,-6,-5,3],
[294,.02,.12,.04,-3,-4,5,0, .80,1.13,-4.44,-15,22,6],
[306,.02,.12,.04,-3,-4,5,0, .80,1.13,-4.44,-15,22,6]
]




const BODY := [
[0,  0.,0.06,0.,0, 0,4,0],
[9,  0.,0.06,0.,0, 0,4,0],
[17, .52,.44,.44,-13,-23,2,4],
[22, .72,.66,.62,-16,-39,2,7],
[25, .59,.74,.46,-8,-37,3,6],
[30,-.05,.39,-.28,9,-5,6,2],
[34,-.46,.55,-.66,16,24,11,-4],
[39,-.75,.94,-.82,20,47,14,-7],
[43,-.76,.82,-.67,17,50,10,-6],
[48,-.54,.62,-.49,7,40,5,-5],
[54, .08,.30,-.32,-10,2,6,-2],
[58, .49,.44,-.30,-16,-25,9,4],
[63, .74,.83,.16,-19,-46,12,6],
[67, .73,.83,.48,-15,-49,9,5],
[71, .54,.70,.40,-8,-41,6,3],
[77,-.06,.42,-.32,10,-4,8,1],
[81,-.53,.64,-.65,16,24,12,-3],
[86,-.84,1.0,-.89,20,46,14,-5],
[90,-.79,.86,-.68,19,51,10,-6],
[95,-.71,.57,-.47,14,47,3,-8],
[98,-.52,.65,-.36,6,39,3,-7],
[104,.06,.28,-.46,-11,1,7,-2],
[108,.51,.55,-.53,-18,-27,12,5],
[114,.84,1.08,-.24,-21,-51,16,9],
[119,.81,1.12,-.01,-18,-54,14,8],
[125,.64,.84,.15,-15,-48,10,6],
[137,.19,.28,.09,-3,-13,5,2],
[149,0.,.06,0.,0,0,4,0],
[160,0.,.06,0.,0,0,4,0]
]

# Each arm in its own handed coordinates. Grip relative to the chest,
# followed by blade yaw, elevation and edge roll in the mech's frame.
# The returning point passes underneath the coming strike.
const FIRST := [
[0,  3.35,1.38,-4.1,  3,23,24],
[9,  3.35,1.38,-4.1,  3,23,24],
[17, 4.15,3.33,-3.91,-53,40,45],
[23, 4.34,4.43,-3.25,-95,37,56],
[25, 4.46,4.54,-3.47,-98,35,60],
[30, 4.08,3.48,-5.62,-47,18,62],
[34, 2.68,2.55,-6.11, 13,-5,64],
[39, 1.35,1.14,-5.38, 85,-27,68],
[44, 1.12,0.37,-4.44,126,-30,72],
[48, 1.92,-.35,-4.16,104,-37,47],
[53, 3.54,-.85,-3.82, 46,-41,29],
[58, 4.88,-.72,-2.88,-24,-34,30],
[64, 5.06,.23,-2.05,-80,-6,50],
[70, 5.34,2.82,-3.04,-105,15,71],
[72, 5.42,3.01,-3.42,-102,16,73],
[77, 4.66,2.71,-5.66,-49,8,77],
[81, 2.83,2.02,-6.32, 13,-5,78],
[86, 1.53,1.56,-5.65, 90,-16,78],
[91, 1.01,.75,-4.50,130,-20,78],
[96, 1.90,-.11,-4.01,108,-29,53],
[102,3.65,-.83,-3.78, 44,-40,32],
[108,4.90,-.66,-2.63,-39,-30,33],
[116,4.79,.38,-1.85,-91, 5,51],
[122,4.23,1.54,-2.21,-85,20,49],
[136,3.76,1.74,-3.46,-22,30,32],
[149,3.35,1.38,-4.10,3,23,24],
[160,3.35,1.38,-4.10,3,23,24]
]
const SECOND := [
[0,  3.35,1.38,-4.10, 3,23,24],
[9,  3.35,1.38,-4.10, 3,23,24],
[22, 3.80,.28,-4.38, 14,-12,34],
[28, 4.45,-.46,-3.62,-12,-18,39],
[34, 4.92,-.12,-2.52,-60,-7,49],
[40, 4.94,1.36,-2.03,-93,11,61],
[46, 4.79,3.57,-3.12,-104,26,66],
[49, 4.96,3.68,-3.67,-100,25,69],
[54, 4.33,3.10,-5.65,-46,12,70],
[58, 2.71,2.31,-6.20, 13,-5,72],
[63, 1.31,1.30,-5.43, 88,-22,72],
[68, 1.12,.51,-4.72,124,-25,74],
[72, 1.84,-.20,-4.17,103,-33,48],
[76, 3.46,-.77,-3.81, 47,-40,30],
[81, 4.76,-.66,-2.78,-27,-33,29],
[87, 4.73,.65,-1.98,-82, 1,43],
[94, 4.31,4.42,-3.33,-99,39,55],
[98, 4.45,4.71,-3.55,-96,37,58],
[104,4.07,3.63,-5.6,-46,20,60],
[108,2.70,2.59,-6.22, 14,-5,62],
[114,1.24,1.10,-5.25, 94,-30,67],
[119,1.02,.67,-4.35,125,-33,71],
[125,1.35,.53,-4.28,111,-31,48],
[134,2.93,.45,-4.78, 54,-14,34],
[144,3.41,1.21,-4.36,  7, 15,25],
[149,3.35,1.38,-4.10,3,23,24],
[160,3.35,1.38,-4.10,3,23,24]
]



const FINISH_BODY := [
[118,.81,1.12,0.,-18,-54,14,8],
[123,.61,.97,.14,-10,-46,10,6],
[132,.16,.78,.32,2,-12,6,1],
[139,-.12,1.18,.37,6,4,13,-5],
[142,-.10,1.22,.21,5,5,14,-5],
[147,.02,.68,-.20,1,1,9,-3],
[152,.14,.28,-.14,-3,-3,2,0],
[158,.20,.47,.23,-5,-6,-4,3],
[164,.12,.60,.41,-4,-5,-3,5],
[170,.04,.42,.17,2,-3,0,6],
[175,-.04,.34,-.33,5,1,6,6],
[181,-.18,.93,-.99,8,4,14,5],
[186,-.25,1.28,-1.13,8,6,18,4],
[192,-.23,1.21,-1.05,6,5,16,3],
[200,-.17,.79,-.58,3,3,10,2],
[211,-.04,.21,-.08,1,0,5,0],
[219,0.,.06,0.,0,0,4,0]
]
const FINISH_FIRST := [
[118,4.62,.67,-1.96,-90,10,51],
[123,4.45,1.75,-2.55,-81,24,35],
[132,2.75,3.45,-4.96,1,31,-26],
[139,2.05,3.07,-5.54,47,29,-72],
[141,2.10,3.02,-5.62,46,28,-74],
[146,2.88,2.93,-6.36,6,17,-76],
[151,5.98,2.23,-5.13,-67,-2,-76],
[157,7.60,1.05,-.98,-114,-17,-61],
[162,7.12,.72,.28,-121,-13,-15],
[167,6.86,.91,.12,-121,0,35],
[171,6.91,1.56,-.87,-111,9,62],
[176,6.53,1.68,-4.58,-73,5,70],
[181,3.54,1.11,-6.35,-5,-10,67],
[186,2.11,.67,-5.13,51,-27,67],
[190,1.78,.71,-4.53,70,-30,62],
[197,1.91,.69,-4.09,57,-27,53],
[208,3.07,.76,-4.64,12,-2,32],
[219,3.35,1.38,-4.1,3,23,24]
]
const FINISH_SECOND := [
[118,1.02,.67,-4.35,124,-33,71],
[123,1.22,.45,-4.38,116,-34,48],
[132,2.05,-.21,-4.27,69,-8,-23],
[139,2.35,-.42,-4.61,49,17,-79],
[141,2.40,-.44,-4.74,48,17,-84],
[146,2.94,-.04,-5.88,6,9,-90],
[151,5.88,.91,-5.16,-66,3,-97],
[157,7.63,2.29,-.97,-114,9,-82],
[162,7.41,3.11,.17,-121,16,-28],
[167,6.97,3.96,-.08,-121,27,28],
[171,6.66,4.31,-1.05,-112,30,60],
[176,6.20,4.18,-4.60,-72,20,66],
[181,3.42,3.92,-6.25,-4,0,64],
[186,2.00,3.72,-5.61,52,-19,67],
[190,1.80,3.62,-5.25,69,-23,64],
[197,1.91,3.33,-4.85,59,-14,53],
[208,3.04,2.11,-4.55,13,20,35],
[219,3.35,1.38,-4.1,3,23,24]
]



func slope(KEYS:Array,i:int,j:int)->float:
	if i==0 or i==KEYS.size()-1:return 0.
	var a: Array=KEYS[i-1]
	var b: Array=KEYS[i]
	var c: Array=KEYS[i+1]
	var p:=float(b[j]-a[j])/float(b[0]-a[0])
	var q:=float(c[j]-b[j])/float(c[0]-b[0])
	return 2.*p*q/(p+q) if p*q>0. else 0.

func sample(KEYS:Array,t:float)->Array:
	var i:=0
	while i<KEYS.size()-2 and t>KEYS[i+1][0]:i+=1
	var a:Array=KEYS[i]
	var b:Array=KEYS[i+1]
	var span:=float(b[0]-a[0])
	var u:=clampf((t-float(a[0]))/span,0.,1.)
	var r:=[t]
	for j in range(1,a.size()):
		var v:=lerpf(a[j],b[j],u*u*(3.-2.*u))
		r.append(v+span*u*(1.-u)*((1.-u)*slope(KEYS,i,j)-u*slope(KEYS,i+1,j)))
	return r

func attach(m:MechModel,i:int,ab:Basis,fb:Basis,holder:Basis)->void:
	m.arms[i].position=m.shoulder(1. if i==1 else -1.)
	m.arms[i].basis=ab
	m.forearms[i].basis=fb
	var rb:=(ab*fb).inverse()*holder
	m.rifles[i].transform=Transform3D(rb,m._grip-rb*TsfHands.gun_wrist(m,i).origin)



func arm(m:MechModel,i:int,b:Basis,k:Array)->void:
	k[2]+=tilt*SwordMoves.AIM_DROP  # (AIM TILT: the grip and the blade's elevation, tilt_keys' for a pair)
	k[3]-=absf(tilt)*SwordMoves.AIM_REACH
	k[5]=tilted(k[5],tilt)
	var side:=1. if i==1 else -1.
	var aim:=Basis(Vector3.UP,deg_to_rad(side*k[4]))*Basis(Vector3.RIGHT,deg_to_rad(k[5]))
	var roll:=deg_to_rad(side*k[6])
	var dir:=b.inverse()*(aim*Vector3.FORWARD)
	var edge:=b.inverse()*(aim*Vector3(-sin(roll),-cos(roll),0.))
	var pose:=MechV3.sword_reach(m,{"f":Vector3(side*k[1],k[2],k[3]),"yaw":rad_to_deg(atan2(-dir.x,-dir.z)),"pitch":rad_to_deg(asin(clampf(dir.y,-1.,1.))),"edge":edge},i)
	if i==1:m._sword_pose=pose
	else:m._sword2_pose=pose
	var ik:=MechV3.sword_pose(m,i,Basis.IDENTITY,pose,i)
	attach(m,i,ik[0],ik[1],ik[2])



func blend_tracks(a:Array,b:Array,f:float)->Array:
	for j in range(1,a.size()):a[j]=lerpf(a[j],b[j],f)
	return a



func grip(m:MechModel,k:Array,b:Basis,elevation:float)->Dictionary:
	var aim:=Basis(Vector3.UP,deg_to_rad(k[11]))*Basis(Vector3.RIGHT,deg_to_rad(elevation))
	var dir:=b.inverse()*(aim*Vector3.FORWARD)
	var roll:=deg_to_rad(k[13])
	var edge:=b.inverse()*(aim*Vector3(-sin(roll),-cos(roll),0.))
	return MechV3.sword_reach(m,{"f":Vector3(k[8],k[9],k[10]),"yaw":rad_to_deg(atan2(-dir.x,-dir.z)),"pitch":rad_to_deg(asin(clampf(dir.y,-1.,1.))),"edge":edge})

func solve(m:MechModel,goal:Dictionary):
	m._sword_pose=goal
	for i in 2:
		var ik:=MechV3.sword_pose(m,i,Basis.IDENTITY,goal)
		attach(m,i,ik[0],ik[1],ik[2])



func paired(track:Array,idx:int,f:float)->Array:
	if idx==SCISSOR:
		var finish:=FINISH_BODY if track==BODY else (FINISH_FIRST if track==FIRST else FINISH_SECOND)
		var target:=sample(finish,f)
		if f<123.:return blend_tracks(sample(track,f),target,smoothstep(118.,123.,f))
		return target
	var end:float=PAIRED[idx][3]
	if f<end:return sample(track,f)
	var elapsed:=f-end
	var a:=sample(track,end+minf(1.1,elapsed))
	var mirrored:=idx%2==0
	var source:=track
	if mirrored and track!=BODY:source=SECOND if track==FIRST else FIRST
	var b:=sample(source,118.+elapsed)
	if mirrored and track==BODY:
		for j in [1,4,5,7]:b[j]=-b[j]
	return blend_tracks(a,b,smoothstep(0.,10.,elapsed))

func single(m:MechModel,k:Array,b:Basis,i:int):
	var side:=1. if i==1 else -1.
	var aim:=Basis(Vector3.UP,deg_to_rad(side*k[11]))*Basis(Vector3.RIGHT,deg_to_rad(k[12]))
	var roll:=deg_to_rad(side*k[13])
	var dir:=b.inverse()*(aim*Vector3.FORWARD)
	var edge:=b.inverse()*(aim*Vector3(-sin(roll),-cos(roll),0.))
	var intent:={"f":Vector3(side*k[8],k[9],k[10]),"yaw":rad_to_deg(atan2(-dir.x,-dir.z)),"pitch":rad_to_deg(asin(clampf(dir.y,-1.,1.))),"edge":edge}
	m._sword_pose=MechV3.sword_reach(m,intent,i)
	var ik:=MechV3.sword_pose(m,i,Basis.IDENTITY,m._sword_pose,i)
	attach(m,i,ik[0],ik[1],ik[2])
	if m._fire_hold>0. or m._sblock_w>.01:return
	var pull:float=k[14]
	var off:=Vector3(-side*3.90,-.08-.38*pull,-2.88+2.08*pull)
	var free:=m.arm_ik(1-i,off,Vector3(-side*.85,-.58,.75))
	var gun:=Basis.from_euler(Vector3(deg_to_rad(-25.-33.*pull),side*deg_to_rad(13.+10.*pull),-side*.12))
	attach(m,1-i,free[0],free[1],gun)

func great(m:MechModel,k:Array,b:Basis,idx:int,f:float):
	solve(m,grip(m,k,b,k[12]))
	if not m.grounded or idx!=3 or f<241. or f>271.:return
	var blade:=m.sword_node()
	if blade==null:return
	var point:=MechV3.blade_pt(MechV3.SWORD_TIP)
	var tip:=blade.global_transform*point
	var floor_y:=m.global_position.y
	if m.ground_fn.is_valid():
		floor_y=clampf(float(m.ground_fn.call(tip.x,tip.z)),floor_y-3.,floor_y+3.)
	var pitch:float=k[12]
	var seek:=smoothstep(241.,248.,f)*(1.-smoothstep(254.,269.,f))
	var goal_y:=lerpf(tip.y,floor_y+.15,seek)
	for it in 4:
		var err:=goal_y-tip.y
		if absf(err)<.02:break
		pitch=clampf(pitch+clampf(err*5.3,-12.,12.),-86.,0.)
		solve(m,grip(m,k,b,pitch))
		tip=blade.global_transform*point
