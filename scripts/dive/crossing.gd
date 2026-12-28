extends Node3D
## Use the game's chaff and Laser-class actors. Only the cues run on the insertion clock.
const Divers := preload("res://scripts/orbital_divers.gd")
const VOLLEYS := [22.36,23.72,25.4,26.5,28.32,29.73]
const SOURCES := [0,2,1,0,1,0]
var m
var fx
var volley := 0
var refracted := 0
var flash_time := -100.
var cloud: Dictionary = {}
var jets := MultiMesh.new()
var heading: Basis

func setup(main,effects,facing: Basis,bounds: AABB) -> void:
	heading = facing
	m = main
	fx = effects
	var panel := PlaneMesh.new()
	panel.size = Vector2.ONE
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/dive/burn.gdshader")
	panel.material = mat
	jets.transform_format = MultiMesh.TRANSFORM_3D
	jets.mesh = panel
	jets.instance_count = 8
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = jets
	batch.custom_aabb = bounds
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(batch)

func fly(t: float, at: Vector3, speed: float) -> void:
	if volley>=VOLLEYS.size() or t<float(VOLLEYS[volley])-.62:
		return
	var swarm: Swarm = m.swarm
	if swarm.lasers.is_empty():
		return
	var actor: Dictionary = swarm.lasers[int(SOURCES[volley]) % swarm.lasers.size()]
	if not Swarm.balive(actor):
		volley+=1
		cloud = {}
		return
	var eye := Swarm.bpos(actor)+Vector3.UP*4.4
	if cloud.is_empty():
		# A bank of flakes below the moving formation, in the world, independent of pilot inventory.
		var ahead := speed*(.62+LaserNet.BEAM_TIME)+66.
		var point := at+Vector3(-36. if volley%2==0 else 36.,-ahead,-ahead*.27)
		if not Game.chaff.al_cloud(point,true):
			volley+=1
			return
		cloud = Game.chaff.clouds.back()
		swarm.laser_firing(actor,0.,.9)
		fx.flash(point,8.,71.,.33,Color(.68,.91,1.,1.3))
		for j in 9:
			var r := Vector3(cos(TAU*j/9.),sin(j*3.8)*.38,sin(TAU*j/9.))
			fx.arc(point,r*143.,3.,.67,22.,Color(.77,.94,1.,1.))
			fx.smoke(point+r*42.,21.,96.,1.52,Color(.61,.74,.88,.23))
	if t<float(VOLLEYS[volley]):
		return
	var center: Vector3 = cloud.centre
	var shell := at-Vector3(0.,1.,.27)*speed*LaserNet.BEAM_TIME
	var crossing := Geometry3D.get_closest_point_to_segment(center,eye,shell)
	var radius: float = Game.chaff.radius(cloud)
	if center.distance_to(crossing)<=radius and Game.chaff.deflect(cloud)>0.:
		crossing = crossing.lerp(center,.76)
		m.lasers.refract_fx(eye,crossing)
		flash_time = t+LaserNet.BEAM_TIME
		# Keep the refracted tails readable against the cloud as the camera plunges past.
		var side := signf(center.x-at.x)
		for j in 3:
			var dir := Vector3(side*(.65+.18*j),.74-.29*j,.31*j-.4)
			fx.arc(crossing,dir*890.,0.,.37,355.,Color(1.,.37,.43,1.),LaserNet.BEAM_TIME)
		fx.flash(crossing,9.,67.,.22,Color(.58,.79,1.,2.),LaserNet.BEAM_TIME)
		refracted+=1
	cloud = {}
	volley+=1

func burn(i: int, feet: Vector3, power: float, h: float, s: float) -> void:
	# Longer, pulsing outer wash around the model's own nozzle flames. Clip at the street.
	for j in 2:
		var side := -1. if j==0 else 1.
		var origin := feet+heading*Vector3(3.85*side,8.6,2.55)
		var plume := heading*Vector3(.069*side,-1.,.106).normalized()
		var breath := 1.+.07*sin(s*51.+i+j)
		var length := minf(h+8.5, (62.+18.*exp(-absf(s-.58)*4.))*power*breath)
		jets.set_instance_transform(i*2+j,Divers._streak_xf(origin,-plume,length))
