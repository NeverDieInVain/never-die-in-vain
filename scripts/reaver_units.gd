class_name ReaverUnits
extends RefCounted
## The Reaver's jump units (scripts/reaver.gd): hip arms and pods on servos, the brake pose, the retro vents. Codex's
## adaptation of our own F-4's (NDIV - Unreal/ReaverFlight/game/jump_units.gd, 2026-12-22), unchanged but for the names and brace() orthonormalizing first (the clips drift).
# F-4 path from Fourth Project mech_model.gd / mech_model_core.gd.
# Use the actual uarm bones as the first joint. Mesh axes differ from the
# TSF, so all angle targets refer to the nozzle frame, never the mesh frame.
var hips:Node3D
var arms:Array[Node3D]=[]
var pods:Array[Node3D]=[]
var main:Array[Node3D]=[]
var reverse:Array[Node3D]=[]
var legs:Array[Node3D]=[]
var sockets:Array[Node3D]=[]
var pitch:=[Vector2.ZERO,Vector2.ZERO]
var swing:=[Vector2.ZERO,Vector2.ZERO]
var toe:=[0.,0.]
var air:=0.
var brake_phase:=0.
var brake_side:=0.
var latch:=0.
var retro:=0.
var stride:=0.
var gone:=[false,false]
var left:=2

func bind(model:Node3D):
	hips=model.find_child("hips",true,false)
	for s in ["l","r"]:
		for name in ["thigh","shin","foot"]:legs.append(model.find_child(name+s,true,false))
		var arm:Node3D=model.find_child("uarm"+s,true,false)
		var pod:Node3D=model.find_child("unit"+s,true,false)
		var mount:Node3D=pod.find_child("socket_unit"+s,true,false)
		arms.append(arm)
		pods.append(pod)
		sockets.append(mount)
		var jet:=ReaverJet.new()
		mount.add_child(jet)
		main.append(jet)
		var back:=ReaverJet.new()
		back.name="Retro"
		pod.add_child(back)
		# The opposite vent sits in the flesh at the upper end of each pod.
		back.position=pod.basis.inverse()*Vector3(.926 if s=="l" else -.926,3.676,1.994)
		# Flare the dorsal mouths outboard to clear the pylon hands.
		back.basis=mount.basis*Basis(Vector3.UP,PI+deg_to_rad(32. if s=="l" else -32.))
		back.scale=Vector3.ONE*.74
		reverse.append(back)
	reset()

func reset():
	air=0.;brake_phase=0.;brake_side=0.;latch=0.;retro=0.;stride=0.
	for i in 2:
		pitch[i]=Vector2.ZERO
		swing[i]=Vector2.ZERO
		toe[i]=deg_to_rad(10.+12.*sin(deg_to_rad(13.)))

static func servo(x:Vector2, target:float, w:float, vmax:float, amax:float, dt:float)->Vector2:
	var n:=maxi(ceili(dt/.008),1)
	var h:=dt/n
	for j in n:
		var a:=clampf(w*w*(target-x.x)-2.*.7*w*x.y,-amax,amax)
		x.y=clampf(x.y+a*h,-vmax,vmax)
		x.x+=x.y*h
	return x

func step_brake(dt:float, cmd:Vector3, throttle:float, grounded:bool):
	var cancel:=cmd.y<-.2 or (grounded and not (cmd.z>1.05 and throttle>1.2))
	var active:=not cancel and throttle>=.1 and cmd.z>.1
	if active:
		if latch<=0.:latch=.205*(1.-brake_phase)
		retro=0.
	latch=0. if cancel else maxf(latch-dt,0.)
	var opening:=active or latch>0.
	brake_side=move_toward(brake_side,clampf(cmd.x,-1.,1.) if active else 0.,dt*8.)
	brake_phase=move_toward(brake_phase,1. if opening else 0.,dt/(.18 if opening else .15 if cancel else .29))
	var want:=clampf(maxf(-cmd.y,cmd.z)*1.3-.1,0.,1.) if throttle>=.1 and brake_phase==0. else 0.
	retro=move_toward(retro,want,dt*(8. if want>retro else 3.))

func brace(restore:Dictionary):
	var w:=smoothstep(0.,1.,brake_phase)*smoothstep(0.,1.,air)
	if w<=0.:return
	restore[hips]=hips.transform
	hips.basis=hips.basis.orthonormalized().slerp(Basis(Vector3.RIGHT,deg_to_rad(5.)),w)
	for i in 2:
		var side:=-1. if i==0 else 1.
		var thigh:=63. if i==0 else 18.
		var bend:=-92. if i==0 else -40.
		var spread:=deg_to_rad(7. if i==0 else 5.)*side
		var foot:=(5. if i==0 else -13.)-5.-thigh-bend
		var poses:=[Basis(Vector3.BACK,spread)*Basis(Vector3.RIGHT,deg_to_rad(thigh)),Basis(Vector3.RIGHT,deg_to_rad(bend)),Basis(Vector3.RIGHT,deg_to_rad(foot))*Basis(Vector3.BACK,-spread)]
		for j in 3:
			var leg:=legs[3*i+j]
			restore[leg]=leg.transform
			leg.basis=leg.basis.orthonormalized().slerp(poses[j],w)

# The legs this frame, in the hips' own space: [from, to] of each thigh, shin and foot (hits() asks up to 100 times).
var _la:=PackedVector3Array()
var _lb:=PackedVector3Array()
const LEG_R:=[1.25,1.7,1.1]

func see_legs():
	var inv:=hips.global_transform.affine_inverse()
	_la.clear();_lb.clear()
	for i in 2:
		var thigh:=inv*legs[i*3].global_transform
		var shin:=inv*legs[i*3+1].global_transform
		var foot:=inv*legs[i*3+2].global_transform
		_la.append_array([thigh.origin,shin.origin,foot.origin])
		_lb.append_array([shin.origin,foot.origin,foot*Vector3(0,-.8,-2.4)])

# Would a jet from here (the hips' space) burn a leg?
func hits(origin:Vector3, axis:Vector3, length:float)->bool:
	var s:=1.
	while s<=length:
		var q:=origin+axis*s
		for i in 6:
			var radius:float=LEG_R[i%3]+.3+.09*s
			if q.distance_squared_to(Geometry3D.get_closest_point_to_segment(q,_la[i],_lb[i]))<radius*radius:return true
		s+=1.5
	return false

# Dead: the jets out, the arms and pods left to the clip.
func cut(dt:float):
	for i in 2:
		main[i].drive(dt,0.)
		reverse[i].drive(dt,0.)
		if gone[i]:
			main[i].visible=false
			reverse[i].visible=false

func drive(dt:float, command:Vector3, power:float, airborne:bool, gait:float, restore:Dictionary):
	dt=clampf(dt,0.,.05)
	air=move_toward(air,1. if airborne else 0.,dt*9.)
	step_brake(dt,command,power,not airborne)
	brace(restore)
	var td:=command.limit_length(1.5)
	var tu:=Vector3(0,.65,0) if brake_phase>0. and td.z>.1 else td
	var mag:=clampf(Vector2(tu.y,tu.z).length()*1.4,0.,1.)
	if tu.y<-.2:mag*=clampf(1.+(tu.y+.2)*2.5,0.,1.)
	var ang:=rad_to_deg(atan2(tu.y*.5,tu.z)) if tu.z>.1 else rad_to_deg(atan2(tu.y,-tu.z))
	var lo:=lerpf(-30.,-85.,clampf(tu.z*1.5,0.,1.))
	var hi:=lerpf(25.,55.,clampf(tu.z,0.,1.))
	var want:=clampf(wrapf(ang-42.,-180.,180.),lo,hi)*mag
	stride+=dt*PI*gait
	for i in 2:
		var side:=-1. if i==0 else 1.
		var arm_goal:=75.*clampf(-tu.x*side*1.4,0.,1.)-12.*clampf(tu.x*side*1.4,0.,1.)
		pitch[i]=servo(pitch[i],want,6.,150.,900.,dt)
		swing[i]=servo(swing[i],deg_to_rad(arm_goal),6.5,deg_to_rad(200.),deg_to_rad(1100.),dt)
		var gm:float=pitch[i].x+12.*sin(2.*stride+.6)*gait
		var tilt:=deg_to_rad(clampf(42.+gm,-60.,160.)-29.*(1.-air))-hips.rotation.x
		var bp:=Basis(Vector3.RIGHT,tilt)
		var base:=Basis(bp.z.cross(Vector3.RIGHT).normalized(),deg_to_rad(9.*cos(stride)*side*gait))*bp
		var axis:=base.z.cross(Vector3.RIGHT*side).normalized()
		var need:=deg_to_rad(10.+12.*clampf(-base.z.y,0.,1.))
		var ra:=Basis(Vector3.BACK,side*swing[i].x)
		var mount:=sockets[i]
		var offset:=mount.basis.inverse()*mount.position
		var joint:=arms[i].position+ra*pods[i].position
		if power>.02 and brake_phase==0. and retro<.9:
			if i==0 or _la.is_empty():see_legs()
			while need<deg_to_rad(70.):
				var trial:=ra*Basis(axis,need)*base
				if not hits(joint+trial*offset,trial.z,clampf(power*12.4,3.,7.)):break
				need+=deg_to_rad(6.)
		if need>toe[i]:toe[i]=lerpf(toe[i],need,1.-exp(-14.*dt))
		elif need<toe[i]-deg_to_rad(5.):toe[i]=move_toward(toe[i],need,deg_to_rad(25.)*dt)
		var nozzle:=ra*Basis(axis,toe[i])*base
		if brake_phase>0.:
			var f:=smoothstep(.17,.76,brake_phase)
			var roll:=smoothstep(0.,.17,brake_phase)
			ra=Basis(Vector3.UP,side*deg_to_rad(25.)*(1.-air)*roll)*Basis(Vector3.BACK,side*lerpf(swing[i].x,deg_to_rad(-16.),f))*Basis(Vector3.RIGHT,deg_to_rad(48.+2.*f)*roll)
			var a:=lerpf(atan2(-base.z.y,base.z.z),deg_to_rad(157.)-hips.rotation.x,smoothstep(.17,1.,brake_phase))
			bp=Basis(Vector3.RIGHT,a)
			var outward:=lerpf(toe[i],deg_to_rad(29.-side*6.*brake_side),f)
			nozzle=Basis(Vector3.BACK,side*swing[i].x*(1.-f))*Basis(bp.z.cross(Vector3.RIGHT*side).normalized(),outward)*bp*Basis(Vector3.BACK,side*deg_to_rad(-25.)*f)
		arms[i].basis=ra
		pods[i].basis=ra.inverse()*nozzle*mount.basis.inverse()
		var burn:=maxf(power*(.55+.45*minf(td.length(),1.)),.7*smoothstep(0.,1.,brake_phase))
		main[i].visible=not gone[i]
		reverse[i].visible=not gone[i]
		if gone[i]:continue
		main[i].drive(dt,burn*(1.-retro))
		reverse[i].drive(dt,burn*retro)
