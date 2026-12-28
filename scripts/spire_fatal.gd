extends Node3D
## The two grip points cross from the sensor image into the seat's own
## 3D world as the feeds fail. CockpitDeath owns this node via _added.
var death
var retinal := false
var side := 1.
var tear := preload("res://scripts/spire_tear.gd").new()
var lips: Array[MeshInstance3D] = []
var anchors: Array[Vector3] = [Vector3.ZERO,Vector3.ZERO]
var shouted := false
var clubs: Array[MeshInstance3D] = []
var cords: Array[ShaderMaterial] = []
var work_light: OmniLight3D
var next := 0
var visor
const HITS := [1.59,1.83,2.28,2.75,3.26,3.64,4.22,4.65]

func begin(sequence) -> void:
	death = sequence
	process_priority = 66
	retinal = death._retinal()
	visible = false
	var zone = Terrain.interior
	if not is_instance_valid(zone) or not zone.get("defences"):
		set_process(false)
		return
	visor = zone.defences.get("canopy")
	if not is_instance_valid(visor):
		set_process(false)
		return
	side = visor.side
	tear.prepare(death.m.cockpit)
	# The dark cavity behind the instruments blocks the sensor sky.
	var backing := QuadMesh.new()
	backing.size = Vector2(4.,3.)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(.012,.026,.032)
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_piece(backing,dark).position.z = -2.27
	var tube := CylinderMesh.new()
	tube.radial_segments = 13
	tube.rings = 74
	tube.height = 1.
	tube.cap_top = false
	tube.cap_bottom = false
	for i in 2:
		var pad := visor.pads[i] as MeshInstance3D
		var skin := pad.material_override.duplicate() as ShaderMaterial
		skin.set_shader_parameter("anchor",Vector3.ZERO)
		skin.set_shader_parameter("stretch",Vector3.ZERO)
		clubs.append(_piece(pad.mesh,skin))
		_lip(1. if i==0 else -1.)
	for i in 8:
		var mat := visor.cords[i].duplicate() as ShaderMaterial
		if i>=2:
			var coat: Variant = mat.get_shader_parameter("h_skin")
			mat.shader = preload("res://shaders/spire_pry.gdshader")
			mat.set_shader_parameter("h_skin",coat)
		mat.set_shader_parameter("extension",1.)
		mat.set_shader_parameter("width",.36 if i<2 else .09-.011*(i%3))
		var cable := _piece(tube,mat)
		cable.scale = Vector3.ONE*.23
		cords.append(mat)
	work_light = OmniLight3D.new()
	work_light.light_color = Color(.24,.76,1.) if retinal else Color(1.,.54,.21)
	work_light.omni_range = 1.85
	work_light.light_energy = .0
	work_light.omni_attenuation = .82
	add_child(work_light)
	print("SPIRE FATAL seat loaded ", "retinal" if retinal else "classic")

func _piece(geometry: Mesh, mat: Material) -> MeshInstance3D:
	var model := MeshInstance3D.new()
	model.mesh = geometry
	model.material_override = mat
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model.extra_cull_margin = 4.
	add_child(model)
	return model

func _lip(s: float) -> void:
	# A cross section of broken glass, laminate, copper and exposed ribs.
	# Both shapes sample the same seam as the display / wall vertices.
	var vs := PackedVector3Array()
	var torn := PackedVector3Array()
	var colors := PackedColorArray()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(113+7*s)
	var steel := Color(.26,.34,.41) if retinal else Color(.105,.16,.21)
	var bevel := Color(.58,.63,.69)
	var foil := Color(.84,.34,.11)
	for strip in 4:
		for n in 42:
			var h := 2.*tear.height/42.
			var y := -tear.height+n*h
			var tab := rng.randf_range(.04,.17)
			for ix: int in [0,1,2,1,3,2]:
				var v := y+h*(ix%2)
				var a := tear.edge(s,v,0.)
				var b := tear.edge(s,v,1.)
				var k := 1.-smoothstep(.36,1.,absf(v/tear.height))
				var offset := Vector3.ZERO
				var col := steel
				match strip:
					0:
						offset = Vector3(.006*s,0.,.016 if ix<2 else -.158)
						col = bevel if ix<2 else Color(.023,.025,.03)
					1:
						offset = Vector3(.004*s,0.,.018) if ix<2 else Vector3(.07*s,0.,.125)
						col = steel if ix<2 else Color(.05,.08,.11)
					2:
						offset = Vector3(.004*s,0.,.021) if ix<2 else Vector3(.017*s,0.,.05)
						col = foil if n%4==0 else bevel
					3:
						offset = Vector3(.03*s,0.,.065) if ix<2 else Vector3(-s*tab*.64,-.025,tab+.083)
						if ix==3:
							offset = Vector3(.045*s,0.,.07)
						col = steel if ix<2 else bevel
				vs.append(a+offset*.018)
				torn.append(b+offset*k)
				colors.append(col)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_COLOR] = colors
	var sh := []
	sh.resize(Mesh.ARRAY_MAX)
	sh[Mesh.ARRAY_VERTEX] = torn
	var mesh := ArrayMesh.new()
	mesh.add_blend_shape(&"curl")
	mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr,[sh])
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	lips.append(_piece(mesh,mat))

func _exit_tree() -> void:
	tear.finish()

func _curve(i: int, a: Vector3, b: Vector3, c: Vector3, d: Vector3, pulse: float) -> void:
	var mat := cords[i]
	mat.set_shader_parameter("root",a/.23)
	mat.set_shader_parameter("shoulder",b/.23)
	mat.set_shader_parameter("bend",c/.23)
	mat.set_shader_parameter("socket",d/.23)
	mat.set_shader_parameter("pull",pulse)

# The small tendrils lead, curl over each torn lip, then stay planted
# while it gives way. The last segment folds back onto the face.
func _probe(i: int, j: int, s: float, t: float, amount: float, pulse: float) -> void:
	var k := 2+i*3+j
	var age := t-1.51-.09*j-.065*i
	var reach := smoothstep(.0,.42,age)
	var wrap := smoothstep(.28,.65,age)
	var loose := smoothstep(3.53+.14*j,4.38+.13*j,t)
	var y := tear.height*((j-1)*.35+.074*s)
	var lip := tear.edge(s,y,amount)
	var root := Vector3(lip.x*.76,y+.026*sin(9.*age+i),lip.z-.048)
	# Continue behind the torn wall to a common arm, outside the opening.
	var phase := float(i*3+j)
	var tail := Vector3(1.23*s,(j-1)*.63,-2.51)
	var arc_base := Vector3(-s*(.22+.26*amount),y+.38*sin(3.*age+phase),tear.z-.38)
	cords[k].set_shader_parameter("tail",tail/.23)
	cords[k].set_shader_parameter("arc",arc_base/.23)
	var arc := sin(PI*reach)
	var contact := lip+Vector3(s*(.063+.025*j),.093*sin(j*3.+s),.023+.109*amount)
	var nose := lip+Vector3(s*(.156+.051*j),.16*cos(3.*j+s),.23+.115*arc)
	var tip := lip.lerp(nose,reach).lerp(contact,wrap)
	var elbow := root+Vector3(-s*(.107+.20*amount),.21*cos(phase*2.+1.6)+.08*sin(8.*age),.32+.15*arc)*maxf(.06,reach)
	var knuckle := tip+Vector3(s*(.112+.025*j),-.245*sin(phase*1.91+.84)+.086*sin(7.*age+j),.246)*reach
	var free := Vector3(s*(.29+.15*sin(t*4.+j)),(j-1)*.23+.13*cos(5.*t+i),-.42)
	tip = tip.lerp(free,loose)
	knuckle = knuckle.lerp(free+Vector3(s*.57,.38*sin(4.*t+2.*j),.1),loose)
	elbow.z+=.34*loose
	_curve(k,root,elbow,knuckle,tip,.55+.4*pulse)
	cords[k].set_shader_parameter("extension",reach)
	cords[k].set_shader_parameter("width",.146-.011*j)
	# Keep the apparent anchor at the moving lip, including during recoil.
	if j==1:
		anchors[i] = lip

func _arm(i: int, s: float, t: float, pulse: float) -> void:
	var pad := clubs[i]
	var age := t-3.12-.28*i
	var growth := smoothstep(0.,.89,age)
	var spread := smoothstep(.27,1.12,age)
	var strike := smoothstep(4.47+.09*i,4.93,t)
	var vert := 1. if i==0 else -1.
	var sway := sin(4.*age+.68*i)
	# A full-size club pushes tip first from behind the cut. Roll it flat
	# against the inner edge before it turns towards the seat.
	var root := Vector3(.18*s,.138*vert,tear.z-.44)
	root.z -= .39*(1.-smoothstep(-.17,.21,age))
	var wrist := root.lerp(Vector3(.405*s,.166*vert+.082*sway,-.88+.045*pulse),growth)
	wrist += Vector3(.055*s,.033*vert,.12)*spread
	wrist = wrist.lerp(Vector3(s*.28,vert*.116,-.454),strike)
	var dir := Vector3(-s*(.19+.66*spread),-vert*(.16+.16*sway),1.-.84*spread+.61*strike).normalized()
	var x := Vector3.BACK.cross(dir).normalized()
	var rot := Basis(x,dir.cross(x),dir).rotated(dir,s*(1.16*(1.-growth)+.29*sway))
	var size := (.084 if retinal else .099)*(1.-.22*strike)
	pad.visible = age>-.17
	pad.transform = Transform3D(rot.scaled(Vector3.ONE*size),wrist)
	pad.material_override.set_shader_parameter("close_grip",.28+.39*spread+.19*sway)
	_curve(i,Vector3(-.69*s,1.37*vert,-2.42),Vector3(-s*(.29+.23*sway),vert*(.62+.13*sway),tear.z-.27),wrist-dir*.47+Vector3(.10*s*sway,-.21*vert,.0),wrist,pulse)
	cords[i].set_shader_parameter("width",.535*maxf(.001,smoothstep(-.25,.09,age)))

func _process(_delta: float) -> void:
	if death.kind!="crush" or death.crush_by!="superior" or death._black_t>=0.:
		visible = false
		set_process(false)
		if shouted:
			EatenVox.stop()
		return
	var t := float(death.t)
	if t<1.50:
		return
	if not tear.opened:
		tear.install(death)
	visible = true
	# Low initial tension, two distinct pulls and a sudden failure of the ribs.
	var amount := .079*smoothstep(1.50,1.76,t)+.24*smoothstep(2.13,2.49,t)
	amount += .268*smoothstep(2.61,2.97,t)+.413*smoothstep(3.09,3.52,t)
	amount -= .035*exp(-absf(t-2.56)*24.)+.037*exp(-absf(t-3.04)*21.)
	amount = clampf(amount,0.,1.)
	tear.move(amount)
	for lip in lips:
		lip.set_blend_shape_value(0,amount)
	if not shouted and t>=2.16:
		shouted = true
		var length := EatenVox.play(death.m.player,"eaten",4.)
		if death._log:
			print("SPIRE FATAL pilot scream ",length,"s at ",t,"s, voice enabled ",Game.voice_on)
	var pulse := 0.
	for beat in HITS:
		pulse = maxf(pulse,exp(-absf(t-beat)*10.))
	for i in 2:
		var s := side*(1. if i==0 else -1.)
		for j in 3:
			_probe(i,j,s,t,amount,pulse)
		_arm(i,s,t,pulse)
	while next<HITS.size() and t>=HITS[next]:
		var point := anchors[next%2]
		death._spark(point+Vector3.BACK*.12)
		death.m.last_resort.hull_sound("hull_tear" if next>=2 else "claw_hit",2. if next>=2 else 1.)
		death.m.cockpit.jolt(.38 if next<4 else 1.03)
		next+=1
	work_light.position = Vector3(.096*sin(t*5.),.14,-.38)
	work_light.light_energy = .44+.72*pulse
