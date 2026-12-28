extends SubViewport

const Gantry := preload("res://scripts/dive/gantry.gd")
var bay := Gantry.new()
var cam := Camera3D.new()
var limb := ShaderMaterial.new()
var key := DirectionalLight3D.new()
var formation: Array[MeshInstance3D] = []
# Pods beside yours. A flight of four shows three, and no second section.
var escorts := 7
var pod
var sheaths := preload("res://scripts/dive/sheaths.gd").new()
var release := Gantry.detached(Gantry.CUT,0)
var mate := Gantry.detached(Gantry.CUT,1)
const EXIT_VELOCITY := Gantry.SEPARATION*(2.*(Gantry.CUT-Gantry.CLEAR))
const OFFSETS := [Vector3(-115,-124,-132),Vector3(111,-112,-66),Vector3(22,-123,-157),
	Vector3(-188,-235,-284),Vector3(-80,-252,-296),Vector3(147,-242,-232),Vector3(241,-222,-200)]
const JOIN_DELAY := [0.,0.,.45,.06,.79,1.22,1.70]
const TRANSVERSE := Vector3(.74,0.,.67)
const HIGH := Vector3(.305,.89,-.337)
const DEEP := Vector3(.596,-.454,-.659)
# Lane spacing in the banked formation. The pairs spread as they enter denser air.
const LANES := [Vector3(-104,-24,93),Vector3(68,-46,76),Vector3(-63,12,137),
	Vector3(-184,-48,308),Vector3(-145,-102,324),Vector3(175,-53,307),Vector3(219,-112,292)]

func build(vehicle, field: Texture2D, pixels: Vector2i) -> void:
	pod = vehicle
	own_world_3d = true
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	size = pixels
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	limb.shader = preload("res://scripts/dive/limb.gdshader")
	limb.set_shader_parameter("field",field)
	limb.set_shader_parameter("earth",ImageTexture.create_from_image(load("res://scripts/dive/earth.res")))
	limb.set_shader_parameter("weather",ImageTexture.create_from_image(load("res://scripts/dive/clouds.res")))
	env.sky.sky_material = limb
	# Direct lighting only. No radiance cubemap rebuild for the animated planet.
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("96bafa")
	env.ambient_light_energy = .58
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 1.15
	env.glow_bloom = .065
	env.glow_strength = 1.05
	cam.environment = env
	add_child(cam)
	cam.current = true
	key.rotation_degrees = Vector3(-42,-51,0)
	key.light_color = Color("ffe3be")
	add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(22,140,0)
	rim.light_color = Color("82c6ff")
	rim.light_energy = 1.1
	add_child(rim)
	add_child(bay)
	add_child(pod)
	add_child(sheaths)
	sheaths.build(pod,field)
	for i in sheaths.COUNT:
		var wing := MeshInstance3D.new()
		wing.mesh = pod.whole
		wing.material_override = pod.paint
		wing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(wing)
		formation.append(wing)
		wing.visible = false
	bay.build(pod,formation[0])

func _join(i: int,t: float) -> Vector3:
	var off: Vector3 = OFFSETS[i]
	var age := t-Gantry.CUT
	if i==0:
		# Cubic Hermite in player-relative space. Both cradles finish pitching
		# before CUT, leaving just the separation velocity at the handover.
		var u := minf(age/3.5,1.)
		return (mate.origin-release.origin).lerp(off,smoothstep(0.,1.,u))+EXIT_VELOCITY*age*(1.-u)*(1.-u)
	# Start above the pod lens, beyond even its maximum upward glance. These
	# are trajectories in the same world for both views, with no opacity cut.
	var start := Vector3(off.x*1.45,65.-.46*off.z,off.z)
	var delay: float = JOIN_DELAY[i]
	return start.lerp(off,smoothstep(delay,delay+3.4,age))

func _lens(t: float, shake: float) -> void:
	# The lens stays on the same capsule while attached, free and under thrust.
	var k := smoothstep(1.5,20.8,t)
	var angle := lerpf(.79,.27,k)
	cam.position = pod.global_position+Vector3(0,-12.,-4.)
	cam.look_at(cam.position+Vector3(0.,-cos(angle),-sin(angle)),Vector3.FORWARD)
	cam.fov = 81.+5.*k
	cam.rotate_object_local(Vector3.BACK,.021*sin(t*.42))

func fly(t: float, heat: float, shake: float, pov := false) -> void:
	limb.set_shader_parameter("clock",t)
	limb.set_shader_parameter("approach",smoothstep(6.,20.8,t))
	key.light_energy = 1.89
	bay.visible = t>=0. and t<Gantry.CUT
	if t<0.:
		pod.visible = false
		cam.position = Vector3.UP*100.
		cam.look_at(Vector3.ZERO,Vector3.FORWARD)
		cam.fov = 61.-15.*smoothstep(-4.,0.,t)
		return
	if bay.visible:
		bay.drive(t)
		if pov:
			_lens(t,shake)
		else:
			bay.frame_camera(t,cam,shake)
		return
	# Only the capsules change reference frame. The empty carrier remains
	# level in the hidden launch bay until the orbital viewport is retired.
	pod.visible = true
	pod.position = Vector3.ZERO
	var out := smoothstep(6.8,10.3,t)
	var roll := smoothstep(13.2,20.8,t)
	var flying := Basis(Vector3.RIGHT, .96-.64*roll)*Basis(Vector3.BACK, -.83*out+.56*roll)*Basis(Vector3.UP, .6*out+.22*roll)
	var align := smoothstep(Gantry.CUT,10.35,t)
	pod.basis = release.basis.slerp(flying,align)
	var jet := smoothstep(3.21,4.24,t)*(1.-smoothstep(9.6,11.8,t))
	pod.burn(t,heat*.59,jet)
	sheaths.begin(t)
	for i in formation.size():
		var wing := formation[i]
		wing.visible = i<escorts
		if not wing.visible:
			sheaths.trail(i,Transform3D.IDENTITY,0.)
			continue
		var off := _join(i,t)
		var lane: Vector3 = LANES[i]
		var target := TRANSVERSE*lane.x+HIGH*lane.y+DEEP*lane.z
		wing.position = off.lerp(target,smoothstep(12.95,16.1,t))+pod.basis.y*(8.*align*sin(t*.42+i*2.))
		wing.basis = mate.basis.slerp(flying,align) if i==0 else pod.basis*Basis(Vector3.UP,i*.3)
		var lead := [.19,.37,.56,1.61,1.82,2.03,2.24][i] as float
		var hot := smoothstep(13.05,16.28,t+lead)
		sheaths.trail(i,wing.transform,.54*hot)
	sheaths.visible = sheaths.active_mask!=0
	if pov:
		_lens(t,shake)
		return
	var eye: Vector3
	var aim: Vector3
	var bank := 0.
	if t < 10.65:
		var arc := smoothstep(7.1,11.5,t)
		eye = Vector3(-31.+37.*arc,32.,54.)
		aim = pod.basis.y*13.+Vector3(-2.,-1.,-2.)
		cam.fov = 48.-7.*arc
		bank = -.16+.19*arc
	elif t < 13.65:
		# A longer crossing shot provides a quiet beat for the flight lead.
		var arc := smoothstep(10.,14.3,t)
		eye = Vector3(98.-65.*arc,74.-23.*arc,71.-32.*arc)
		aim = Vector3(-11.,-6.+14.*arc,-27.+22.*arc)
		cam.fov = 54.-9.*arc
		bank = .32-.44*arc
	elif t < 15.36:
		# A forward camera bolted to the outer rail, looking past the toe.
		eye = pod.basis*Vector3(11.,22.,-4.)
		aim = pod.basis*Vector3(17.,-11.,-6.)
		cam.fov = 74.
		bank = -.27
	else:
		var arc := smoothstep(14.6,21.3,t)
		eye = Vector3(-39.-8.*arc,46.-4.*arc,66.-14.*arc)
		aim = pod.basis.y*13.+Vector3(1.,-2.,0.)
		cam.fov = 58.-6.*arc
		bank = -.09+.19*arc
	cam.position = eye
	cam.look_at(aim)
	cam.rotate_object_local(Vector3.BACK,bank+shake*.004*sin(t*39.))
	cam.rotate_object_local(Vector3.RIGHT,shake*.007*cos(t*52.))
