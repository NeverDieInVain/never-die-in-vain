extends RefCounted
## J-20 four-blade spin only. Distances are metres, viewed from behind.
## The moving pair of ellipses leaves the centreline open. The ordinary
## four metal edges keep their own contacts outside these added surfaces.
const NONE:=0
const ROLL:=1
const AIR:=2
const GROUND:=3
const LOOP:=4
const OFFSET:=18.
const WIDTH:=15.
const HEIGHT:=18.5
const OUTER:=OFFSET+WIDTH
const DEPTH:=2.
var active:=NONE
var previous:=Transform3D.IDENTITY
var seen:={}
var linked:=false

func reset():
	active=NONE
	linked=false
	seen.clear()

static func frame(pose:Transform3D,segments:Array,mode:int)->Transform3D:
	var c:=pose.origin
	var y:=0.
	for edge in segments:y+=edge.a.y
	c.y=y*.25
	# In the ground 360 the base does not turn. Follow the rotating line
	# between the two real tips, not the stationary root of the mech.
	var axis:=pose.basis.x
	if mode==GROUND or mode==LOOP:
		var across:Vector3=segments[1].b-segments[0].b
		if Vector2(across.x,across.z).length_squared()>1.:axis=across
	axis.y=0.
	axis=axis.normalized()
	return Transform3D(Basis(axis,Vector3.UP,axis.cross(Vector3.UP)),c)

static func inside(q:Vector3)->bool:
	var u:=(absf(q.x)-OFFSET)/WIDTH
	var v:=q.y/HEIGHT
	return u*u+v*v<=1.

# Test the target volume against the moving sheet, not against a radius
# centred on the pilot. The returned point always lies on a valid lobe.
static func contact(planes:Array[Transform3D],p:Vector3,radius:float)->Vector3:
	for plane in planes:
		var q:Vector3=plane.inverse()*p
		if absf(q.z)>radius or absf(q.y)>HEIGHT+radius or absf(q.x)>OUTER+radius:continue
		var side:=signf(q.x)
		if side==0.:side=1.
		var edge:=Vector3(q.x,q.y,0.)
		if not inside(q):
			var x:=absf(q.x)-OFFSET
			var f:=1./sqrt(x*x/(WIDTH*WIDTH)+q.y*q.y/(HEIGHT*HEIGHT))
			edge=Vector3(side*(OFFSET+x*f),q.y*f,0.)
		if q.distance_squared_to(edge)<radius*radius:return plane*edge
	return Vector3.INF

static func sweep(previous:Transform3D,current:Transform3D,continuous:bool)->Array[Transform3D]:
	var frames:Array[Transform3D]=[]
	var travel:=current.origin.distance_to(previous.origin)
	if continuous and travel<36.:
		# Include angular velocity: both tips can move a long way even
		# while the pilot's position is almost stationary.
		var angle:=previous.basis.x.angle_to(current.basis.x)
		var n:=clampi(ceili((travel+OUTER*angle)/(DEPTH*1.65)),1,40)
		for i in range(1,n):frames.append(previous.interpolate_with(current,float(i)/n))
	frames.append(current)
	return frames

func advance(mode:int,pose:Transform3D,segments:Array)->Array[Transform3D]:
	if active!=mode:seen.clear()
	var current:=frame(pose,segments,mode)
	var poses:=sweep(previous,current,linked and active==mode)
	linked=true
	previous=current
	active=mode
	return poses
