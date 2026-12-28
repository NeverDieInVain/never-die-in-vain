extends Node3D
## Local view of the outside of the TSF's head sensor. Model in metres,
## in the same 3D viewport as the arm, behind the actual cockpit panels.
const FEELER = preload("res://shaders/spire_feeler.gdshader")
const CRACK = preload("res://shaders/spire_crazing.gdshader")
var main
var boss
var pads: Array[MeshInstance3D] = []
var cords: Array[ShaderMaterial] = []
var chips: Array[MeshInstance3D] = []
var held: Dictionary
var elapsed := 0.
var recoil := 0.
var beats := 0
var side := 1.
var lamp: OmniLight3D

func build(owner_boss, game, grip: Mesh, skin: ShaderMaterial) -> void:
	main = game
	boss = owner_boss
	visible = false
	process_priority = 70
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var tube := CylinderMesh.new()
	tube.radial_segments = 14
	tube.rings = 51
	tube.height = 1.
	tube.cap_bottom = false
	tube.cap_top = false
	# Average the terminal ring on the longest recurved hook. This also
	# follows rebakes with different radial tessellation.
	var data := grip.surface_get_arrays(0)
	var pos: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = data[Mesh.ARRAY_TEX_UV]
	var count := 0
	for v in pos.size():
		if uv[v].x==7. and uv[v].y==1. and pos[v].z>3.18 and pos[v].x<0.:
			tooth+=pos[v]
			count+=1
	tooth/=float(maxi(1,count))
	for i in 2:
		var pad := _piece(grip,skin.duplicate())
		pad.material_override.set_shader_parameter("anchor",tooth)
		pad.material_override.set_shader_parameter("clutch",1.)
		pad.material_override.set_shader_parameter("tension",1.)
		pads.append(pad)
		chips.append(_fracture(i))
	for i in 8:
		var mat := ShaderMaterial.new()
		mat.shader = FEELER
		mat.set_shader_parameter("width",.53 if i<4 else (.056 if i%2==0 else .041))
		mat.set_shader_parameter("terminal",1. if i>=2 else .0)
		mat.set_shader_parameter("extension",.0 if i>=4 else 1.)
		_piece(tube,mat)
		cords.append(mat)
	lamp = OmniLight3D.new()
	lamp.position = Vector3(0.,.51,-1.12)
	lamp.light_color = Color(1.,.55,.35)
	lamp.omni_range = 5.7
	lamp.omni_attenuation = .8
	add_child(lamp)
	set_process(false)

func _piece(mesh: Mesh, mat: ShaderMaterial) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.extra_cull_margin = 12.
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi

# Two long fault lines per contact, in glass coordinates. The tracer that
# builds the cracks and the living probe both sample these exact knots.
const FAULTS := [
	[Vector3.ZERO,Vector3(.117,.039,0),Vector3(.178,.026,0),Vector3(.29,.111,0),
	 Vector3(.39,.117,0),Vector3(.457,.204,0),Vector3(.58,.24,0),Vector3(.673,.307,0),Vector3(.84,.32,0)],
	[Vector3.ZERO,Vector3(.084,-.067,0),Vector3(.19,-.075,0),Vector3(.26,-.159,0),
	 Vector3(.372,-.16,0),Vector3(.473,-.224,0),Vector3(.54,-.286,0),Vector3(.67,-.319,0),Vector3(.77,-.414,0)]
]
const STRIKES := [1.17,1.79]
const TUGS := [1.52,2.21,2.79,3.29,3.54]
var tugs := 0
var tooth := Vector3.ZERO

func _line(mesh: ImmediateMesh, p: Vector3, q: Vector3, size: float) -> void:
	var right := (q-p).normalized().cross(Vector3.BACK)*size
	for stroke in 2:
		var edge := right*(1.54 if stroke==0 else .66)
		var offset := right*(-.46 if stroke==0 else .67)
		var value := .0 if stroke==0 else 1.
		for v in [p-edge,p+edge,q+edge,q+edge,q-edge,p-edge]:
			var point: Vector3 = v+offset
			mesh.surface_set_uv(Vector2(point.length(),value))
			mesh.surface_add_vertex(point+Vector3.BACK*(.003*stroke))

func _fracture(i: int) -> MeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = 8942+i
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for branch in 17:
		var p := Vector3.ZERO
		var angle := (branch+rng.randf_range(-.32,.32))*TAU/17.
		var step := rng.randf_range(.024,.091)
		for j in 8:
			var turn := angle+rng.randf_range(-.53,.53)
			var d := Vector3(cos(turn),sin(turn),0.)
			var q := p+d*step*rng.randf_range(.61,1.22)
			if branch<2:
				q = FAULTS[branch][j+1]
			_line(mesh,p,q,(.0052-.00048*j)*(1.55 if branch<2 else .72))
			if j in [2,5] and (branch<2 or branch%2==0):
				var spur := q+(q-p).rotated(Vector3.BACK,.81)*1.49
				_line(mesh,q,spur,.0024)
				_line(mesh,spur,spur+(q-p)*.89,.0017)
			p=q
	# Slivers around a puncture catch light when the skin of the canopy flexes.
	for j in 15:
		var a := TAU*j/15.
		var d := Vector3(cos(a),sin(a),0)
		var e := d.rotated(Vector3.BACK,.42)
		var shine := 2.+rng.randf()
		for v in [d*.012,d*rng.randf_range(.092,.21),e*rng.randf_range(.041,.123)]:
			mesh.surface_set_uv(Vector2(v.length(),shine))
			mesh.surface_add_vertex(v)
	mesh.surface_end()
	var mat := ShaderMaterial.new()
	mat.shader = CRACK
	return _piece(mesh,mat)

func capture(arm: Dictionary) -> void:
	held = arm
	side = arm.side
	elapsed = 0.
	recoil = 0.
	beats = 0
	tugs = 0
	set_process(true)

func _curve(idx: int, a: Vector3, b: Vector3, c: Vector3, d: Vector3, load_k: float) -> void:
	var mat := cords[idx]
	mat.set_shader_parameter("root",a)
	mat.set_shader_parameter("shoulder",b)
	mat.set_shader_parameter("bend",c)
	mat.set_shader_parameter("socket",d)
	mat.set_shader_parameter("pull",load_k)

func _probe(i: int, j: int, age: float, tension: float, wrist: Vector3, f: Basis, plate: Transform3D) -> void:
	var idx := 4+i*2+j
	var t := age-.10-j*.34
	var k := smoothstep(-.24,.58,t)*(1.-smoothstep(.0,.31,recoil))
	var start := wrist+f*Vector3(.31 if j==0 else -.36,.54,1.56+j*.32)
	var mat := cords[idx]
	mat.set_shader_parameter("extension",k)
	if k<=.001:
		return
	# The free end sweeps until it finds the split, travels down it and
	# repeatedly tests a weak spot. Recoil plucks the tip out first.
	var slide := clampf((t-.38)*4.42+.51*sin(9.*t+i),0.,7.95)
	var a := int(slide)
	var point: Vector3 = FAULTS[j][a].lerp(FAULTS[j][a+1],slide-a)
	point+=Vector3(-.105,.029,-.061)*tension*(1.-smoothstep(.0,.83,point.length()))
	var search := 1.-smoothstep(.33,.72,t)
	var test := smoothstep(.68,1.39,t)*(.5+.5*sin(14.*t+1.4*j))
	point+=Vector3(.099*sin(9.*t),.146*cos(12.*t),-.16)*search
	point.z += .027+.154*test
	var target := plate*point
	var tip := start.lerp(target,k)
	# Probe curls sideways as the point presses through the split.
	tip+=plate.basis*Vector3(.076*sin(13.*t),.052*cos(8.*t),.024)*test
	var fl := 1. if j==0 else -1.
	var curve := plate.basis*Vector3(.08*cos(11.*t+i),fl*(.34+.094*sin(9.*t+i)),.21)
	var p1 := start+(f.z*.72+curve)*k
	var p2 := tip+(curve*.87-plate.basis.x*.18-Vector3.BACK*(.28+.13*test))*k
	_curve(idx,start,p1,p2,tip,k*(.56+.44*test))

func _wind(i: int, t: float) -> float:
	var age: float = t-STRIKES[i]
	var s := side*(1. if i==0 else -1.)
	var up := 1. if i==0 else -1.
	var reach := smoothstep(-1.04,.0,age)
	var release := smoothstep(.1+i*.06,.91,recoil)
	var latch := smoothstep(-.12,.11,age)*(1.-smoothstep(.01,.22,recoil))
	var jerk := exp(-absf(age)*15.)*(1.-release)
	var tension := 0.
	for j in TUGS.size():
		var x: float = t-TUGS[j]-.065*i
		var force := 1. if j%2==i or j>=3 else .51
		tension += force*smoothstep(-.19,.0,x)*(1.-smoothstep(.0,.24,x))
	tension = minf(tension,1.)*latch
	var plate := Transform3D(Basis(Vector3.LEFT*s,Vector3.DOWN*up,Vector3.BACK),
			Vector3(s*(.79 if i==0 else .87),.397 if i==0 else -.323,-2.04))
	var mark := chips[i]
	mark.transform = plate
	mark.visible = age>=.0
	var crack: ShaderMaterial = mark.material_override
	crack.set_shader_parameter("strain",tension)
	crack.set_shader_parameter("split",.045+.17*smoothstep(0.,.14,age)+.39*maxf(.0,age)+.09*tension)
	crack.set_shader_parameter("opacity",1.-smoothstep(.31,1.,recoil))

	# Roll the club around the curved edge of the sensor. As the tooth
	# seats, solve the wrist from the point of contact instead of the reverse.
	var anchor := plate*Vector3(-.105*tension,.029*tension,-.061*tension)
	var arc := sin(PI*reach)
	var target := anchor+Vector3(s*7.32,up*.16,-2.56)*(1.-reach)
	target+=Vector3(s*.26,up*1.23,-.2)*arc
	target+=Vector3(0.,0.,.043*latch+.077*jerk)
	target+=Vector3(s*7.36,-up*.97,-2.)*release+Vector3(.0,up*.77,-.48)*sin(release*PI)
	var yaw := .41+.39*arc+.13*sin(4.4*t+i)+.19*tension
	var axis := Vector3(-s*cos(yaw),-up*sin(yaw),-.53+.91*reach-.16*tension-.44*release).normalized()
	var cross_axis := Vector3.BACK.cross(axis).normalized()
	var frame := Basis(cross_axis,axis.cross(cross_axis),axis)
	frame = frame.rotated(axis,s*(1.64*(1.-reach)+.17*sin(t*5.+i)+.29*tension-1.37*release))
	var scale_k := .51 if i==0 else .47
	var joint := target-frame*(tooth*scale_k)
	var pull := Vector3(s*.51,up*.13,-.25)*tension
	var wrist := joint+pull
	var pad := pads[i]
	pad.transform = Transform3D(frame.scaled(Vector3.ONE*scale_k),joint)
	pad.material_override.set_shader_parameter("stretch",frame.transposed()*pull/scale_k)
	pad.material_override.set_shader_parameter("close_grip",latch*(.4+.46*tension+.11*sin(8.*t)))
	# A travelling bend climbs the rim, then flattens when the wrist pulls.
	# Equal tangents at the join keep both lengths of each arm continuous.
	var mid := Vector3(s*(4.96-1.67*reach+.43*tension),up*(-.98+1.14*reach+.28*sin(4.*t+i)),-3.83+.41*reach)
	# Sweep the upstream curve in from beyond both edges. Its far end
	# remains behind the pilot, including during a wide free-look.
	var wind := smoothstep(.14+i*.21,1.33+i*.29,t)*(1.-smoothstep(.18,.98,recoil))
	mid+=Vector3(s*3.68,-up*.43,-.44)*(1.-wind)
	var tangent := Vector3(-s*.26,up*1.21,-.18)
	var base := Vector3(-s*8.36,-up*4.44,1.9)
	var bend := Vector3(s*1.41,-up*(6.87-5.32*wind+.31*sin(4.*t)),-6.52)
	# The two corners bind one after another as the coil takes up slack.
	bend.y-=up*2.6*(1.-wind)
	_curve(i,base,bend,mid-tangent,mid,tension)
	_curve(2+i,mid,mid+tangent,wrist-axis*.94,wrist,tension)
	for j in 2:
		_probe(i,j,age,tension,wrist,frame,plate)
	return maxf(jerk,tension)

func _process(dt: float) -> void:
	var attached: bool = not held.is_empty() and held.state=="grip" and held.who==Game.player
	var fatal: bool = main.last_resort!=null and main.last_resort.crush_kind=="superior"
	if fatal and CockpitDeath.inst!=null:
		# Hold on the torn sensor through the cut to the physical cockpit.
		if CockpitDeath.inst.t>=1.52:
			visible = false
			held = {}
			set_process(false)
			return
		attached = false
		elapsed = minf(4.04,elapsed+dt)
	elif attached:
		elapsed = held.t
	else:
		recoil = minf(1.,recoil+dt*1.85)
	var pilot = Game.player
	var live: bool = is_instance_valid(pilot) and pilot.alive and pilot.phase=="mech"
	if not live or recoil>=1. or (boss.dead and not fatal):
		visible = false
		held = {}
		set_process(false)
		return
	visible = main.sensor_cam.current and main.cockpit.screens=="video" and not main.chase
	if attached:
		held.filaments.multimesh.visible_instance_count = 0 if visible else -1
	# Advance the cue cursors even in chase view so switching to the seat
	# never plays back a set of stale impacts at once.
	while attached and beats<STRIKES.size() and elapsed>=STRIKES[beats]:
		if visible:
			pilot.jolt.emit(.74)
			var hit := Vector3(side*(3. if beats==0 else -3.),15.,-3.)
			boss._sound_at("seal",pilot.pos+pilot.render_basis()*hit,-5.,1.28-.28*beats)
			if Game.sfx:
				Game.sfx.play_hull("claw_hit",1.,.055,1.24-.32*beats)
		beats += 1
	while attached and tugs<TUGS.size() and elapsed>=TUGS[tugs]:
		if visible:
			var power := .3+.065*tugs
			pilot.jolt.emit(power)
			var shake := float(Game.settings.get("shake",1.))
			main.cockpit.head_vel.x += side*(1. if tugs%2==0 else -1.)*.42*power*shake
			if Game.sfx and tugs!=4:
				Game.sfx.play_hull("metal_twist",-5.+tugs,.046,.73+tugs*.115)
		tugs += 1
	if not visible:
		return
	global_transform = Transform3D(pilot.render_basis()*Basis(Vector3.RIGHT,.15),main.cockpit.eye_mount)
	var force := maxf(_wind(0,elapsed),_wind(1,elapsed))
	var panic := smoothstep(1.61,3.56,elapsed)
	lamp.light_color = Color(1.,.61,.41).lerp(Color(1.,.22,.135),panic*.76)
	lamp.light_energy = smoothstep(.36,1.21,elapsed)*(.69+panic*.81+force*1.19)*(1.-recoil)
