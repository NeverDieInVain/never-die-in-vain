extends Node3D
## The player and their wingmate start on the same shuttle. Drop the actual
## descent nodes off its rails, then fly them in the viewport's reference frame.
const Kit := preload("res://scripts/dive/hsst.gd")
const RELEASE := 3.2
const CLEAR := 5.75
const CUT := 7.85
const CENTRE := Vector3(0.,17.,0.)
# The second cradle's additional displacement as the pair peel apart.
const SEPARATION := Vector3(-8.,-7.6,-9.8)
var ship := MeshInstance3D.new()
var capsules: Array[Node3D] = []
var hold := Vector3.ZERO
var pair := Vector3.ZERO
var released := false

func build(vehicle: Node3D, mate: MeshInstance3D) -> void:
	ship.mesh = Kit.new().shuttle()
	ship.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ship.position = Vector3.UP*(-Kit.MOUNT_Y)
	add_child(ship)
	capsules.assign([vehicle,mate])
	var frame := Basis(Vector3.RIGHT,PI*.5)
	for j in 2:
		var pod := capsules[j]
		pod.reparent(ship,false)
		var slot := Vector3(Kit.MOUNT_X if j==0 else -Kit.MOUNT_X,Kit.MOUNT_Y,0.)
		pod.transform = Transform3D(frame,slot-frame*CENTRE)
		pod.visible = true

# Evaluate from the release clock so the exact cut pose is independent of fps.
static func detached(t: float, j: int) -> Transform3D:
	var age := maxf(0.,t-RELEASE)
	var peel := maxf(0.,t-CLEAR)
	var side := 1. if j==0 else -1.
	var centre := Vector3(Kit.MOUNT_X,-2.55*age-3.02*age*age,-1.42*age*age)
	centre.x *= side
	centre += (Vector3(4.,0.,-6.8)+SEPARATION*float(j))*peel*peel
	var frame := Basis(Vector3.RIGHT,PI*.5-.61*smoothstep(.72,4.62,age))
	frame *= Basis(Vector3.BACK,-side*.085*smoothstep(0.,2.1,peel))
	return Transform3D(frame,centre-frame*CENTRE)

func drive(t: float) -> void:
	if t>=RELEASE and not released:
		for pod in capsules:
			pod.reparent(get_parent(),true)
		released = true
	pair = Vector3.ZERO
	for j in 2:
		var pod := capsules[j]
		pod.visible = true
		if released:
			pod.transform = detached(t,j)
		var pivot := pod.global_transform*CENTRE
		pair += pivot*.5
		if j==0:
			hold = pivot
	capsules[0].burn(t,0.,smoothstep(6.84,7.59,t))

func frame_camera(t: float,cam: Camera3D,shake: float) -> void:
	var eye: Vector3
	var target: Vector3
	var bank := -.13
	if t<3.68:
		# Look across the keel and then under both attachment points.
		var arc := smoothstep(-.8,4.6,t)
		eye = Vector3(68.+24.*arc,22.-49.*arc,-108.+41.*arc)
		target = Vector3(0.,12.-6.*arc,0.)
		cam.fov = 42.-5.*arc
		bank += .09*arc
	elif t<5.94:
		# Keep both rails in frame until the capsules clear them.
		var arc := smoothstep(3.45,6.13,t)
		target = pair+Vector3(0,7.-6.*arc,0.)
		eye = target+Vector3(-29.+21.*arc,-29.+42.*arc,-76.+20.*arc)
		cam.fov = 44.-3.*arc
		bank = -.075-.1*arc
	else:
		var arc := smoothstep(5.77,8.1,t)
		target = hold+Vector3(-7.+7.*arc,0.,-2.)
		eye = hold+Vector3(49.-7.*arc,21.,-33.+60.*arc)
		cam.fov = 49.
		bank = -.19+.16*arc
	cam.position = eye
	cam.look_at(target)
	var kick := (1.-smoothstep(0.,.29,absf(t-RELEASE)))+smoothstep(6.91,7.5,t)
	cam.rotate_object_local(Vector3.BACK,bank+.003*kick*shake*sin(t*49.))
