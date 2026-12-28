extends Control
## The virtual lens rides on flexures inside a fixed armour ring. Its view,
## the inner seal and the sight respond at different rates to the same impulse.
const Housing := preload("res://scripts/dive/housing.gd")
const OPEN := -3.8
const RELEASE := 3.2
const SPLIT := 31.2
var liner := Housing.new()
var frame := Housing.new()
var upper := Housing.new()
var lower := Housing.new()
var glare := -100.
var last_motion := -100.
var demand := Vector2.ZERO
var gimbal := Vector2.ZERO
var offset := Vector2.ZERO
var roll := 0.
var aperture := 0.
var rattle := AudioStreamPlayer.new()
var latch := AudioStreamPlayer.new()
var unlatch := false
var burn_started := false
var pressure := ShaderMaterial.new()

func setup(cover: ColorRect) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var plates := [liner,frame,upper,lower]
	for i in plates.size():
		var piece: Control = plates[i]
		add_child(piece)
		piece.build(i)
		piece.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pressure.shader = preload("res://scripts/dive/pressure.gdshader")
	cover.material = pressure
	for speaker in [rattle,latch]:
		add_child(speaker)
		speaker.bus = Game.sfx_bus()
	rattle.stream = load("res://audio/sfx/canopy_rattle_loop.ogg").duplicate()
	rattle.stream.loop = true
	latch.stream = load("res://audio/sfx/latch_1.mp3")
	latch.volume_db = -10.

func glance(motion: Vector2, t: float) -> void:
	demand = (demand+motion*.0013).clamp(Vector2(-.24,-.16),Vector2(.24,.16))
	last_motion = t

static func _kick(age: float, hz: float, decay: float) -> float:
	return 0. if age<0. else sin(age*hz)*exp(-age*decay)

func _sound(t: float, strength: float, duck: bool) -> void:
	if t>=OPEN+.14 and not unlatch:
		unlatch = true
		if t<OPEN+.36:
			latch.play()
	if strength>.01:
		if not rattle.playing:
			rattle.play()
		rattle.pitch_scale = .76+.35*strength
		rattle.volume_db = -26.+12.*strength-(5. if duck else 0.)
	elif rattle.playing:
		rattle.stop()

func standby() -> void:
	visible = false
	rattle.stop()
	latch.stop()
	demand = Vector2.ZERO
	gimbal = Vector2.ZERO

func expose(cam: Camera3D, grade: ShaderMaterial, t: float, dt: float, hot: float, shake: float, duck: bool) -> void:
	visible = true
	if t-last_motion>.72:
		demand *= exp(-3.9*dt)
	gimbal = gimbal.lerp(demand,1.-exp(-11.*dt))
	var settle := 1.-smoothstep(SPLIT-1.2,SPLIT-.12,t)
	var look := gimbal*settle
	var a := t-RELEASE
	var b := t-5.75
	var c := t-6.86
	var jettison := t-(SPLIT-.29)
	var snap := _kick(a,17.,4.6)+.59*_kick(b,24.,6.)-.46*_kick(c,18.,3.8)
	var air := smoothstep(11.8,17.,t)*(1.-.69*smoothstep(20.,26.,t))
	var thump := _kick(t-glare,35.,9.)
	var flicker := 0. if t<glare else exp(-(t-glare)*8.5)
	var grain := .5*sin(42.1*t)+.28*sin(67.31*t+.4)+.22*cos(29.2*t)
	var jitter := air*(.74+.26*sin(7.33*t))*grain
	var tilt := smoothstep(3.1,4.9,t)*(1.-smoothstep(5.3,8.6,t))
	var bank := .095*tilt-.105*smoothstep(5.75,7.55,t)*(1.-smoothstep(8.2,12.4,t))
	roll = bank+shake*(.047*snap+.011*jitter+.012*thump+.043*_kick(jettison,29.,4.))
	var pitch := shake*(.072*snap+.012*jitter+.015*thump-.037*_kick(jettison,23.,5.))
	var yaw := shake*(.014*snap+.007*air*sin(35.*t)+.011*thump)
	var fov := 4.6*smoothstep(3.18,3.65,t)*(1.-smoothstep(4.,5.5,t))
	fov += 5.*smoothstep(6.8,7.34,t)*(1.-smoothstep(7.5,10.,t))
	cam.fov += fov+shake*(1.7*snap+.72*thump)
	cam.rotate_object_local(Vector3.UP,-look.x+yaw)
	cam.rotate_object_local(Vector3.RIGHT,-look.y+pitch)
	cam.rotate_object_local(Vector3.BACK,roll)
	var k := minf(size.x/1280.,size.y/720.)
	offset = Vector2(look.x*36.-yaw*155.,look.y*32.+pitch*112.)
	frame.position = -offset*.37*k
	liner.position = offset*.63*k
	aperture = smoothstep(OPEN+.1,OPEN+.83,t)
	var d := aperture*(size.y*.5+10.*k)
	upper.position.y = -d
	lower.position.y = d
	upper.visible = aperture<1.
	lower.visible = upper.visible
	var after := smoothstep(19.,22.,t)*(1.-smoothstep(22.,29.,t))
	var glow := maxf(hot,after*.41)*(.92+.08*grain)
	var flash := flicker+.82*smoothstep(-.19,0.,t-SPLIT)
	for part in [liner,frame]:
		part.metal.set_shader_parameter("glow",glow)
		part.metal.set_shader_parameter("glint",flash)
		part.metal.set_shader_parameter("drift",.37*sin(t*.63)+.21*tilt)
	grade.set_shader_parameter("lens_pulse",flicker)
	grade.set_shader_parameter("lens_load",air)
	grade.set_shader_parameter("lens_kick",shake*(snap+.8*thump+jitter*.43))
	var rumble := clampf(air*.9+.21*absf(snap)+.2*absf(thump),0.,1.)*smoothstep(-.02,.2,SPLIT-t)
	_sound(t,rumble,duck)

func suit(cover: ColorRect, cockpit, s: float, shock: float, shake: float) -> void:
	# The native cockpit remains live underneath. A short peripheral dim on the
	# hard burn relaxes before touchdown, then the TSF absorbs the landing.
	if s>=.53 and not burn_started:
		burn_started = true
		if s<.73:
			cockpit.jolt(.51)
	var load_g := smoothstep(.51,.94,s)*(1.-smoothstep(2.14,3.29,s))
	var impact := 0. if s<3.4 else exp(-(s-3.4)*8.)
	var power := (load_g+.52*impact)*clampf(shake,0.,1.)
	cover.visible = shock>.001 or power>.001
	pressure.set_shader_parameter("shock",shock)
	pressure.set_shader_parameter("force_g",power)
