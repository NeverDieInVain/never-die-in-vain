extends Node3D
## World coordinates throughout. Parent to world_root to inherit the game's floating origin.
const Divers := preload("res://scripts/orbital_divers.gd")
const Fx := preload("res://scripts/defence_fx.gd")
const CLOUD := 20.8
const SPLIT := 31.2
const FALL := 3.4
const HEIGHT := 570.
const COAST := .53
const TOUCH := 6.
# Join the two curves at ignition without a speed discontinuity.
const V := (2.*HEIGHT-TOUCH*(FALL-COAST))/(FALL+COAST)
const BRAKE := (V-TOUCH)/(2.*(FALL-COAST))
const LEAD := [0.,.19,.37,.56,1.61,1.82,2.03,2.24]
const AIR := preload("res://scripts/dive/crossing.gd")
# The long panels go along roads, never into the landing circle.
const SPOTS := [Vector2(5,-24),Vector2(17,37),Vector2(72,-14),Vector2(-74,-13),
	Vector2(-21,39),Vector2(101,8),Vector2(31,-27),Vector2(-99,13),Vector2(-35,-29)]
var pod
var sheaths
var fx := Fx.new()
var m
var ground: Array[Vector3] = []
var trail_bounds: AABB
var heading: Basis
var pilots: Array = []  # Wingman, or RemotePilot in a wing: a human's machine, and on a guest the host's AI too.
var hulls: Array[MeshInstance3D] = []
var streaks := MultiMesh.new()
var fragments: Array = []
var struck := 0
var contacts := 0
var losses := [0,0]
var hits := 0
var pulse := 0.
var crossing := AIR.new()
var lamp := OmniLight3D.new()
var land_mask := 0
var split_mask := 0
var air := 0.
var quake := 0.
var next_puff := 0.
var parking: Array[bool] = []
var sleeping := 0
var sites := PackedVector3Array()
var cooled: StandardMaterial3D
var _rng := RandomNumberGenerator.new()

func setup(main, vehicle) -> void:
	_rng.seed = 714
	m = main
	pod = vehicle
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	heading = Basis(Vector3.UP,m.player.yaw)
	ground.append(m.player.pos)
	for w in Game.wing:
		if (w is Wingman or (Net.online() and w is RemotePilot and w.flight=="wing")) and w.slot<=8:
			pilots.append(w)
	# My own four come first: they are the ones beside me, drawn in full. Solo there is only one section.
	var mine := (Net.my_slot-1)/4 if Net.online() else -1
	pilots.sort_custom(func(a,b):
		var near_a: bool = (a.slot-1)/4==mine
		var near_b: bool = (b.slot-1)/4==mine
		return a.slot<b.slot if near_a==near_b else near_a)
	for w in pilots:
		ground.append(w.pos)
		# Model readiness normally depends on the gameplay camera approaching.
		# Resolve the initial pose here, before the music and launch clock start.
		var slot := ground.size()-1
		if w.model.is_processing():
			var before := Time.get_ticks_usec()
			w.model._pose(0.)
			if "--dive-profile" in OS.get_cmdline_user_args():
				print("DIVE warm ",slot," pose ms ",(Time.get_ticks_usec()-before)*.001)
			w.model.set_process(false)
			sleeping |= 1<<slot
		if w is RemotePilot:
			parking.append(false)
			w.set_process(false)  # Its state packets would pull it back to the ground.
		else:
			parking.append(w.story_park)
			w.story_park = true
			w.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		w.visible = false
		var shell := MeshInstance3D.new()
		shell.mesh = pod.whole
		shell.material_override = pod.paint
		shell.visible = false
		shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(shell)
		hulls.append(shell)
	# These batches use world coordinates. Include both sections, from cloud
	# break through braking, even when the mission is far from the map origin.
	var footprint := AABB(ground[0],Vector3.ZERO)
	var jets := footprint
	for i in ground.size():
		footprint = footprint.expand(ground[i])
		if i<4:
			jets = jets.expand(ground[i])
	# Allow for a 500 m streak behind the highest shell.
	var top := _pod_position(0,altitude(CLOUD-SPLIT))-ground[0]
	trail_bounds = footprint.expand(footprint.end+top+Vector3(0,500,135)).grow(80.)
	# Sample the fixed terrain once, including the skip path.
	for i in ground.size():
		for piece in (9 if i==0 else 2):
			sites.append(_impact_point(i,piece))
	cooled = pod.paint.duplicate() as StandardMaterial3D
	cooled.emission_energy_multiplier = 0.
	fx.cap = Vector3i(240,256,96)
	fx.flash_fog_free = true
	add_child(fx)
	fx.set_process(false)
	add_child(crossing)
	crossing.setup(m,fx,heading,jets.expand(jets.end+Vector3.UP*HEIGHT).grow(32.))
	lamp.light_color = Color("83caff")
	lamp.light_energy = 0.
	lamp.omni_range = 37.
	add_child(lamp)
	# One batch handles all seven secondary trails.
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	var glow := ShaderMaterial.new()
	glow.shader = preload("res://shaders/shell_streak.gdshader")
	glow.set_shader_parameter("tint",Color(1.,.47,.16,1.25))
	glow.set_shader_parameter("width",9.)
	glow.set_shader_parameter("fade0",4000.)
	glow.set_shader_parameter("fade1",6500.)
	plane.material = glow
	streaks.transform_format = MultiMesh.TRANSFORM_3D
	streaks.mesh = plane
	streaks.instance_count = pilots.size()
	var node := MultiMeshInstance3D.new()
	node.multimesh = streaks
	node.custom_aabb = trail_bounds
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	visible = false

static func altitude(s: float) -> float:
	if s < 0.:
		return HEIGHT - V*s + 12.*s*s
	if s<COAST:
		return HEIGHT - V*s
	var left := maxf(FALL-s,0.)
	return TOUCH*left + BRAKE*left*left

static func sink(s: float) -> float:
	if s<0.:
		return V-24.*s
	return minf(V,TOUCH+2.*BRAKE*(FALL-s)) if s<FALL else 0.

func _wake(i: int) -> void:
	if sleeping & (1<<i):
		pilots[i-1].model.set_process(true)
		sleeping &= ~(1<<i)

func _site(i: int,piece: int) -> Vector3:
	return sites[piece if i==0 else 9+2*(i-1)+piece]

func _impact_point(i: int, piece: int) -> Vector3:
	var offset: Vector2 = SPOTS[piece] if i==0 else Vector2(-18.,-7.) if piece==0 else Vector2(18.,7.)
	var end := ground[i]+Vector3(offset.x,0,offset.y)
	end.y = Terrain.height(end.x,end.z)
	return end

func _strike(i: int, piece: int, end: Vector3, silent := false) -> void:
	# Nine physical plates on the player and two trajectory proxies on each escort.
	# The same event resolves skips so a partial skip cannot double-credit kills.
	var bit := 1<<(piece if i==0 else 9+2*(i-1)+piece)
	if hits & bit:
		return
	hits |= bit
	contacts += 1
	if not Net.is_host():
		return  # The host's plates do the killing. A guest hears of each one dead.
	var radius := float(Divers.PIECES[piece].kill) if i==0 else 36.
	var slot: int = Net.my_slot if i==0 else pilots[i-1].slot
	var count: int
	if (i>=4 or silent) and not Net.online():  # A batch kill says nothing to the guests.
		# NDIV's batch kill updates the swarm and HUD without allocating remote
		# corpse batches. Preserve the flight's individual kill credits too.
		count = m.swarm.vaporise(end,radius)
		Game.add_stat(slot,"kills",count)
	else:
		count = m.swarm.blast_kill(end,radius,slot)
	losses[int(i>=4)] += count

func _wing_strike(i: int, piece: int, end: Vector3) -> void:
	_strike(i,piece,end)
	fx.flash(end+Vector3.UP*4.,11.,53.,.31,Color(1.,.68,.34,1.7))
	fx.smoke(end+Vector3.UP*6.,12.,37.,2.7,Color(.42,.37,.3,.57))
	if i<4:
		quake = maxf(.44,quake)
		Game.bombing.ring(end+Vector3.UP*1.5,6.,84.,.48)
		for j in 6:
			var dir := Vector3(cos(TAU*j/6.),.8,sin(TAU*j/6.))
			fx.arc(end+Vector3.UP*2.,dir*48.,44.,1.1,7.,Color(1.,.56,.2,1.))

func _break_up() -> void:
	fx.flash(pod.position+Vector3.UP*13.,8.,52.,.22,Color(1.,.77,.4,1.))
	# All other shells have opened, so their shared paint can remain on the hot plates.
	pod.paint.emission_energy_multiplier = .22
	for i in pod.pieces.size():
		var part: MeshInstance3D = pod.pieces[i]
		part.reparent(self)
		var end := _site(0,i)
		var spec: Dictionary = Divers.PIECES[i]
		var duration := float(spec.t)*.96
		var v := (end-part.position)/duration+Vector3.UP*(4.9*duration)
		var dir := (end-ground[0]).normalized()
		var axis := dir.cross(Vector3.UP).normalized()
		fragments.append({"mesh":part,"start":part.transform,"end":end,"v":v,"time":duration,
			"axis":axis,"spin":_rng.randf_range(2.2,4.5),"hit":false})
		fx.arc(part.position,v,9.8,duration,43.,Color(1.,.52,.16,1.))
		for j in 3:
			fx.arc(part.position,dir*(28.+j*9.)+Vector3.DOWN*(115.+j*9.),10.,.63,7.,Color(1.,.83,.56,1.))
	pod.visible = false

func _debris(s: float) -> void:
	for i in fragments.size():
		var f: Dictionary = fragments[i]
		if f.hit:
			continue
		var part: MeshInstance3D = f.mesh
		var b0: Transform3D = f.start
		if s<f.time:
			part.position = b0.origin + f.v*s + Vector3.DOWN*4.9*s*s
			part.basis = Basis(f.axis,f.spin*s)*b0.basis
			continue
		f.hit = true
		_strike(0,i,f.end)
		struck += 1
		var spec: Dictionary = Divers.PIECES[i]
		part.material_override = cooled
		part.position = f.end + Vector3.UP*float(spec.stand)
		part.basis = Basis(f.axis,float(spec.tilt[1]))*b0.basis
		part.visibility_range_end = 780.
		quake = maxf(1.3 if i==0 else (.78 if i<4 else .34),quake)
		pulse = maxf(.32 if i==0 else .085,pulse)
		var size := float(spec.size)*.89
		if i<=2:
			ShellImpact.blast(fx,f.end,size,0.,1.,Vector3.INF,ShellImpact.NAVAL if i==0 else ShellImpact.SHELL,f.v)
			if Game.boom:
				Game.boom.play_explosion("naval" if i==0 else "shell",f.end)
		else:
			fx.explosion(f.end,size)
		for j in 6:
			var ang := TAU*j/6.
			var push := Vector3(cos(ang),.68,sin(ang))
			fx.arc(f.end,push*size*3.1,46.,.86,8.,Color(1.,.49,.14,.95))
			fx.smoke(f.end+push*size*.58,4.,size*1.35,2.35,Color(.25,.18,.13,.69))

func _contact(i: int) -> void:
	land_mask |= (1<<i)
	var n := 10 if i==0 else (4 if i<4 else 1)
	for j in n:
		var dir := Vector3(cos(TAU*j/n),.17,sin(TAU*j/n))
		fx.smoke(ground[i]+dir*9.,6.,21.,2.6,Color(.58,.53,.47,.38))
	if i==0:
		quake = 1.58
		Game.bombing.ring(ground[i]+Vector3.UP,3.,54.,.4)

func _drive(i: int, s: float, h: float) -> void:
	var feet := ground[i]+Vector3.UP*h
	var power := smoothstep(COAST-.08,COAST+.03,s)*(1.-smoothstep(FALL-.22,FALL+.04,s))
	if i<4:
		crossing.burn(i,feet,power,h,s)
	if i==0:
		var p: PilotMech = m.player
		p.pos = feet
		p.prev_pos = feet
		p.agl = h
		p.vel = Vector3.DOWN*sink(s)
		p.accel = Vector3.UP*(2.*BRAKE) if s>=COAST and s<FALL else Vector3.ZERO
		p.grounded = s>=FALL
		p.throttle = power
		p.thrust_local = Vector3.UP*power
		p.ff_burn = power
		p.hop_crouch = .94*smoothstep(FALL-.11,FALL+.04,s)*(1.-smoothstep(FALL+.14,FALL+.76,s))
		lamp.position = feet+Vector3(0.,6.,3.)
		lamp.light_energy = power*(5.+1.2*sin(s*47.))
	else:
		var w = pilots[i-1]
		if w is RemotePilot and w.process_mode==Node.PROCESS_MODE_DISABLED:
			return  # They left the sortie on the way down: main_net has put the machine away.
		w.visible = true
		w.noe = false
		w.agl = h
		w.pos = feet
		w.position = feet
		w.rotation.y = w.yaw
		w.model.throttle = power
		w.model.thrust_dir = Vector3.UP*power
		w.model.grounded = s>=FALL
	if s>=FALL and (land_mask & (1<<i))==0:
		_contact(i)

# Readouts use the TSF's feet. The heat shield extends below the stowed machine.
const FOOT_OFFSET := 7.65
func _pod_position(i: int, h: float) -> Vector3:
	var drop := maxf(h-HEIGHT,0.)
	return ground[i]+Vector3(0,h-FOOT_OFFSET,drop*.27*smoothstep(0.,450.,drop))

func step(t: float, dt: float) -> void:
	if not visible:
		visible = true
		fx.set_process(true)
	quake = move_toward(quake,0.,dt*4.3)
	pulse = move_toward(pulse,0.,dt*2.65)
	var s := t-SPLIT
	air = altitude(s)
	var warmth := .05+.51*(1.-smoothstep(-6.,-.3,s))
	if s<0.:
		pod.position = _pod_position(0,air)
		pod.rotation = Vector3(.26*smoothstep(0.,1.6,-s),.32*sin(s*.73),.09*sin(s*1.6))
		pod.burn(t,warmth,0.)
		crossing.fly(t,pod.position,sink(s))
		m.player_model.visible = false
	elif fragments.is_empty():
		pod.transform = Transform3D(Basis.IDENTITY,_pod_position(0,HEIGHT))
		pod.burn(t,0.,0.)
		_break_up()
		m.player_model.visible = true
	if s>=0.:
		_debris(s)
		_drive(0,s,air)
		if air<84. and air>1. and t>next_puff:
			next_puff = t+.055
			for side in [-1,1]:
				var dir := Vector3(cos(t*38.)*side,.14,sin(t*38.)*side)
				fx.smoke(ground[0]+dir*(22.-air*.2),4.,20.,1.32,Color(.58,.49,.39,.46))
	sheaths.begin(t)
	for i in range(1,ground.size()):
		var u := s + float(LEAD[i])
		if u>=-.12:
			_wake(i)
		var h := altitude(u)
		var at := _pod_position(i,h)
		var shell := hulls[i-1]
		shell.visible = u<0. and i<4
		if u<0.:
			shell.position = at
			shell.rotation.x = .26*smoothstep(0.,1.6,-u)
			var plasma := .76*(1.-smoothstep(-5.9,-.02,u))
			var scale_fx := Vector3.ONE if i<4 else Vector3(1.55,1.36,1.55)
			sheaths.trail(i-1,Transform3D(shell.basis*Basis.from_scale(scale_fx),at),plasma)
			streaks.set_instance_transform(i-1,Divers._streak_xf(at,Vector3(0,-1,-.27).normalized(),minf(500.,h*.21)))
		else:
			if (split_mask & (1<<i))==0:
				split_mask |= 1<<i
				sheaths.trail(i-1,Transform3D.IDENTITY,0.)
				streaks.set_instance_transform(i-1,Transform3D(Basis.from_scale(Vector3.ZERO),Vector3.ZERO))
				var split := ground[i]+Vector3.UP*HEIGHT
				fx.flash(split,16.,52.,.3,Color(1.,.58,.24,1.))
				# Glowing arcs instead of separate mesh simulations on the other shells.
				for piece in 2:
					var end := _site(i,piece)
					var duration := 1.39+.32*piece
					fx.arc(split,(end-split)/duration+Vector3.UP*4.9*duration,9.8,duration,58.,Color(1.,.61,.21,1.))
			for piece in 2:
				if u>=1.39+.32*piece and not (hits & (1<<(9+2*(i-1)+piece))):
					_wing_strike(i,piece,_site(i,piece))
			_drive(i,u,h)
	sheaths.visible = sheaths.active_mask!=0

func pod_camera(t: float, shake: float) -> void:
	var cam: Camera3D = m.chase_cam
	var k := smoothstep(-4.,0.,t-SPLIT)
	var axis := Vector3(0.,-1.,-.27+.23*k).normalized()
	cam.position = Game.to_render(pod.position+axis*4.+Vector3.FORWARD*3.)
	cam.look_at(cam.position+axis,Vector3.FORWARD)
	cam.fov = 86.-6.*k
	cam.rotate_object_local(Vector3.BACK,.046*sin(t*.52))

func camera(t: float, shake: float) -> void:
	var s := t-SPLIT
	var cam: Camera3D = m.chase_cam
	var at := _pod_position(0,air)
	var eye: Vector3
	var aim: Vector3
	var bank := 0.
	if s< -6.6:
		# Wide enough to pick up both flights in the dive.
		var k := smoothstep(-10.4,-6.6,s)
		eye = at+Vector3(-184.+108.*k,201.-70.*k,225.-83.*k)
		aim = at+Vector3(95.,-114.,-176.)
		cam.fov = 69.-5.*k
		bank = -.14+k*.11
	elif s< -3.65:
		var k := smoothstep(-6.6,-3.65,s)
		eye = at+Vector3(-129.+45.*k,21.+75.*k,118.-32.*k)
		aim = at+Vector3(18.,-54.,-32.)
		cam.fov = 67.-9.*k
		bank = .22-.37*k
	elif s<0.:
		var k := smoothstep(-3.65,0.,s)
		eye = at+Vector3(36.-19.*k,50.-8.*k,39.+5.*k)
		aim = at+Vector3(0.,10.,-3.)
		cam.fov = 48.+10.*k
		bank = .11*(1.-k)
	elif s>=.78 and s<1.78:
		# A street camera holds on the incoming toe and the BETA underneath.
		var pan := smoothstep(.74,1.34,s)
		eye = ground[0]+Vector3(-31.-6.*pan,25.,40.+3.*pan)
		aim = ground[0]+Vector3(5.,40.-34.*pan,-24.)
		cam.fov = 63.+10.*pan
		bank = -.076
	else:
		var open := smoothstep(0.,.74,s)
		var close := smoothstep(1.64,FALL+.21,s)
		var recovery := smoothstep(FALL-.84,FALL+.86,s)
		eye = at+Vector3(17.-47.*open+30.*close,42.+9.*open-37.*close,44.+2.*open-14.*close)
		aim = at+Vector3(0.,10.-2.*close,-5.*(1.-close))
		cam.fov = 58.+17.*open-5.*recovery+6.*exp(-absf(s-COAST)*9.)
		bank = -.145*sin(close*PI)
	# The close cameras follow the authored flight heading and clear rising terrain.
	if s>=0.:
		eye = ground[0]+heading*(eye-ground[0])
		aim = ground[0]+heading*(aim-ground[0])
		eye.y = maxf(eye.y,Terrain.surface(eye.x,eye.z)+3.)
	cam.position = Game.to_render(eye)
	cam.look_at(Game.to_render(aim))
	var burn := smoothstep(COAST-.05,COAST+.02,s)*(1.-smoothstep(FALL-.51,FALL,s))
	var bump := (quake+(.72 if s<0. else .73*burn))*shake
	cam.rotate_object_local(Vector3.RIGHT,.014*bump*sin(t*43.))
	cam.rotate_object_local(Vector3.BACK,bank+.014*bump*cos(t*53.))
	cam.translate_object_local(Vector3(.28*cos(t*74.),.34*sin(t*66.),.42*sin(t*53.))*bump)

func finish(skip: bool) -> void:
	for i in ground.size():
		if skip:
			for piece in (9 if i==0 else 2):
				_strike(i,piece,_site(i,piece),true)
			land_mask |= 1<<i
		_drive(i,FALL+1.,0.)
		if i>0:
			_wake(i)
			var w = pilots[i-1]
			if w is RemotePilot:
				w.set_process(true)
				continue
			w.story_park = parking[i-1]
			w.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT
			w.reset_physics_interpolation()
	m.player_model.visible = true
	m.player.vel = Vector3.ZERO
	m.player.ground_h = ground[0].y
	if skip:
		queue_free()
	else:
		# No per-frame script after landing. Free the impact pools once the dust has gone.
		for shell in hulls:
			shell.queue_free()
		pod.queue_free()
		sheaths.queue_free()
		crossing.queue_free()
		lamp.queue_free()
		fragments.clear()
		streaks.visible_instance_count = 0
		cooled = null
		sites.clear()
		get_tree().create_timer(6.).timeout.connect(fx.queue_free)
