extends HiveDefences
## Black Marrow's encounter. Reuse the Hive's voxel hits,
## pilot damage, warning layer, live wing list and reliable "hv" channel.
const ROUND := 12
const HEALTH := 13
const WINDUP := 14
const THROW := 15
const HOLD := 16
const RELEASE := 17
const STRUGGLE := 18
const IMPACT := 19
const PROGRESS := 20
const BREACH := 21
const BASE := Vector3(0,-1990,-95)
const MAX_REACH := 1260.
const SHOT := 20
const SHOT_AI := 5  # an AI pilot's round: three of them put out more than twice a player's
const HEALTH_EACH := 24750  # more for each player past the first
const SLAP := 24.
var hp := 45000  # (12,000 till 2026-12-25: the wing never fired at it)
var maximum := 45000
var dead := false
var wound := 0.
var collapse := 0.
var arms: Array[Dictionary] = []
var next_arm := 0
var attack_in := 2.1
var last_slot := -1
var sync_in := 0.
var last_sync := -4.
var pending := 0
var impact := Vector3.ZERO
var budgets := {}
var dirty := false
var crown_mat: ShaderMaterial
var focus := Vector2.ZERO
var attacks := 0
var slaps := 0
var grabs := 0
var crushes := 0
var canopy

func bind_canopy() -> void:
	if is_instance_valid(canopy):
		return
	var game = _main()
	if not game or not game.cockpit or arms.is_empty() or DisplayServer.get_name()=="headless":
		return
	canopy = preload("res://scripts/spire_canopy.gd").new()
	Game.world_root.add_child(canopy)
	canopy.build(self,game,arms[0].palm.mesh,arms[0].palm.material_override)
	for material in canopy.cords:
		space._bind_coat(material)

func _build_superior(d: Dictionary) -> void:
	var spec := d.duplicate()
	spec.stingers = 2
	super(spec)
	_crown(space.section_node(d))
	var cord := CylinderMesh.new()
	cord.height = 1.
	cord.radial_segments = 18
	cord.rings = 223
	cord.cap_top = false
	cord.cap_bottom = false
	var palm := _organ("grip")
	for i in 2:
		var arm: Dictionary = _tails[_tails.size()-2+i]
		arm.side = 1. if i == 0 else -1.
		arm.root = BASE+Vector3(arm.side*11.,124.,5.)
		arm.d0 = Vector3(arm.side,.61,.28).normalized()
		arm.index = i
		arm.tip = arm.root
		arm.spec = arm.spec.duplicate()
		arm.spec.reach = MAX_REACH
		arm.mi.mesh = cord
		arm.mat.shader = preload("res://shaders/spire_stinger.gdshader")
		arm.filaments = _breach_mesh()
		arm.pull = 0.
		arm.heavy = false
		arm.axis = Vector3.BACK
		arm.palm = MeshInstance3D.new()
		arm.palm.mesh = palm
		arm.palm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var skin := ShaderMaterial.new()
		skin.shader = preload("res://shaders/spire_grip.gdshader")
		arm.palm.material_override = skin
		Game.world_root.add_child(arm.palm)
		arm.curve = _coil(arm,0.)
		arms.append(arm)
		_pose(arm)
	maximum += HEALTH_EACH*clampi(Net.roster.size()-1,0,7) if Net.online() else 0
	hp = maximum
	_sup.hp = hp

func _organ(part: String) -> ArrayMesh:
	var f := FileAccess.open("res://data/zones/hive_spire_%s.bin"%part,FileAccess.READ)
	if not f:
		push_error("Missing spire_crown.py bake")
		return null
	var count := f.get_32()
	var elements := f.get_32()
	if f.get_length()!=8+count*40+elements*4:
		push_error("Truncated Superior mesh")
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = f.get_buffer(count*12).to_vector3_array()
	arrays[Mesh.ARRAY_NORMAL] = f.get_buffer(count*12).to_vector3_array()
	arrays[Mesh.ARRAY_TEX_UV] = f.get_buffer(count*8).to_vector2_array()
	arrays[Mesh.ARRAY_TEX_UV2] = f.get_buffer(count*8).to_vector2_array()
	arrays[Mesh.ARRAY_INDEX] = f.get_buffer(elements*4).to_int32_array()
	var geo := ArrayMesh.new()
	geo.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return geo

func _crown(parent: Node3D) -> void:
	crown_mat = ShaderMaterial.new()
	crown_mat.shader = preload("res://shaders/spire_crown.gdshader")
	var organ := MeshInstance3D.new()
	organ.mesh = _organ("crown")
	organ.scale = Vector3.ONE*SIZE
	organ.position = BASE
	organ.material_override = crown_mat
	organ.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	organ.extra_cull_margin = 30.
	parent.add_child(organ)

# A wound spiral at the crown, a travelling release and a terminal wrap
# around the locked machine. Each end of the curve has a finite tangent.
const LINKS := 64
const PAD_LENGTH := 3.7
const SHELL := 135.
const SIZE := SHELL/495.
const GRIP := 12.
const CRUSH := 44.
const BREAK_RANGE := 44.
const CRUSH_TIME := 3.6

func _coil(arm: Dictionary, wind: float) -> PackedVector3Array:
	var side := float(arm.side)
	var phase := _t*.97+float(arm.index)*2.64
	var breathe := sin(phase)
	var yaw := .26*sin(phase*.61)
	if wind>0.:
		var aim: Vector3 = arm.aim-BASE
		yaw = lerp_angle(yaw,atan2(aim.x,aim.z),wind)
	var face := Vector3(sin(yaw),0.,cos(yaw))
	var out := Vector3.UP.cross(face)*side
	var up := Vector3.UP
	var root: Vector3 = arm.root
	var radius := 30.+6.*sin(phase*.83)-wind*4.
	var arc := lerpf(PI*(1.38+.32*sin(phase*.86)),PI*(3.54 if arm.heavy else 2.88),wind)
	var center := BASE+out*(68.+10.*breathe+7.*wind)+up*(158.+11.*cos(phase*.87)+9.*wind)+face*23.
	var start := center-out*radius
	var p := PackedVector3Array()
	p.resize(LINKS+1)
	for j in 17:
		var f := j/16.
		p[j] = root.bezier_interpolate(root+out*16.+up*(12.+5.*breathe),start-up*13.-face*4.,start,f)
	for j in range(17,65):
		var u := (j-16)/48.
		var a := PI-u*arc
		var r := radius*(1.-.45*wind*u)+4.*sin(u*PI)*cos(phase-u*4.)
		var depth := (48.+23.*wind)*u+7.*sin(u*PI)*sin(phase-u*4.3)
		p[j] = center+(out*cos(a)+up*sin(a))*r+face*depth
	return p

func _extension(arm: Dictionary, dest: Vector3, swing: float, wrap: float) -> PackedVector3Array:
	var root: Vector3 = arm.root
	var side := float(arm.side)
	var radial := Vector3(dest.x-BASE.x,0,dest.z-BASE.z).normalized()
	if radial.length_squared()<.01:
		radial = Vector3.BACK
	var out := Vector3.UP.cross(radial)*side
	var end := dest
	var turn := 0.
	var capture: bool = arm.state=="grip"
	var phase := _t*2.8+float(arm.index)*PI
	var tight := smoothstep(.36,1.34,float(arm.t)) if capture else 0.
	var radius := lerpf(10.4,5.4,tight)
	if arm.heavy:
		# The coil starts on the far shoulder, winds past the back and
		# tightens. Its radius never crosses the pilot's cockpit.
		end += out*radius-Vector3.UP*5.
		turn = wrap*TAU*1.27
	else:
		end += out*lerpf(53.,-68.,swing)+Vector3.UP*5.*sin(swing*PI)
	var p := PackedVector3Array()
	p.resize(LINKS+1)
	var span := root.distance_to(end)
	var bend := minf(128.,span*.21)
	var p1 := root+out*(53.+11.*cos(phase))+radial*(72.+span*.15)+Vector3.UP*52.
	var p2 := end+out*bend-radial*(span*.23)+Vector3.UP*(52.+bend*.33)
	# The last part approaches the socket tangent to the forming loop.
	if arm.heavy:
		p2 = end-radial*(span*.28)+Vector3.UP*12.+out*5.
	var head := lerpf(64.,30.,wrap)
	for j in range(int(head)+1):
		var u := float(j)/head
		var wave := (out*sin(phase-8.*u)+Vector3.UP*cos(phase*.9-8.*u))*sin(PI*u)*sin(PI*u)
		p[j] = root.bezier_interpolate(p1,p2,end,u)+wave*(4.+bend*.075)
	for j in range(int(head)+1,65):
		var u := float(j-head)/(64-head)
		var a := u*turn
		p[j] = dest+(out*cos(a)+radial*sin(a))*radius+Vector3.UP*(u*wrap*10.-5.)
	return p

func _blend_cord(a: PackedVector3Array, b: PackedVector3Array, t: float, delay: float) -> PackedVector3Array:
	a = a.duplicate()
	for j in 65:
		var offset := delay*j/64.
		a[j] = a[j].lerp(b[j],smoothstep(offset,1.-delay+offset,t))
	return a

# Smooth in space before transporting a normal down the centreline.
# Both shader and articulated palm use this exact frame at the socket.
func _pose(arm: Dictionary) -> void:
	if not arm.has("index"):
		super(arm)
		return
	var p: PackedVector3Array = arm.curve
	for k in 3:
		var prev := p[0]
		for j in range(1,64):
			var keep := p[j]
			p[j] = .25*(prev+2.*keep+p[j+1])
			prev = keep
	var us := PackedVector3Array()
	var vs := PackedVector3Array()
	us.resize(65)
	vs.resize(65)
	var axis: Vector3 = arm.axis
	var tangent := Vector3.UP
	for j in 65:
		var next := p[maxi(j-1,0)].direction_to(p[mini(j+1,64)])
		if next.length_squared()>.5:
			tangent = next
		if absf(tangent.dot(axis))>.998:
			axis = Vector3.RIGHT if absf(tangent.x)<.9 else Vector3.BACK
		vs[j] = tangent.cross(axis).normalized()
		axis = vs[j].cross(tangent).normalized()
		us[j] = axis
	arm.axis = us[0]
	arm.curve = p
	arm.tdir = tangent
	arm.tip = p[64]+tangent*PAD_LENGTH
	var palm_frame := Basis(axis,vs[64],tangent)
	if arm.state=="grip" and is_instance_valid(arm.who):
		var inward := p[64].direction_to(_torso(arm.who)).slide(tangent)
		if inward.length_squared()>.02:
			var face := inward.normalized()
			var roll := vs[64].signed_angle_to(face,tangent)
			palm_frame = palm_frame.rotated(tangent,roll*smoothstep(.44,.99,arm.t))
	arm.palm.transform = Transform3D(palm_frame,p[64])
	arm.palm.visible = arm.mi.visible
	arm.mat.set_shader_parameter("jp",p)
	arm.mat.set_shader_parameter("ju",us)
	arm.mat.set_shader_parameter("jv",vs)
	arm.mat.set_shader_parameter("collapse",collapse)
	for mat in [arm.mat,arm.palm.material_override]:
		mat.set_shader_parameter("clutch",1. if arm.heavy else 0.)
		mat.set_shader_parameter("tension",arm.pull)
	arm.palm.material_override.set_shader_parameter("close_grip",smoothstep(.35,1.34,arm.t) if arm.state=="grip" else 0.)

func _expression(dt: float) -> void:
	var threat := 0.
	var squeeze := 0.
	var look := Vector2.ZERO
	for arm in arms:
		threat = maxf(threat,arm.pull)
		if arm.heavy:
			squeeze = maxf(squeeze,arm.pull)
		if is_instance_valid(arm.who):
			var dir := (BASE+Vector3(0,165,42)).direction_to(_torso(arm.who))
			look = Vector2(dir.x,dir.y)
	focus = focus.lerp(look,1.-exp(-dt*5.))
	crown_mat.set_shader_parameter("focus",focus)
	crown_mat.set_shader_parameter("fury",threat)
	crown_mat.set_shader_parameter("clutch",squeeze)
	crown_mat.set_shader_parameter("collapse",collapse)
	crown_mat.set_shader_parameter("wound",wound)

func in_arena(p: Vector3) -> bool:
	return p.y < -1190. and p.y > -2030. and Vector2(p.x/810.,(p.z-148.)/865.).length_squared() < 1.

# Within the surface tolerance of the baked field in gen_hive_voxel.py.
func _shell(point: Vector3) -> bool:
	var q := point-BASE
	if q.y < 1. or q.y > SHELL+3. or absf(q.x)>70. or absf(q.z)>70.:
		return false
	var t := clampf(q.y/(.97*SHELL),0.,1.)
	var r := .95*62.7*pow(maxf(0.,1.-pow(t,2.4)),.62)*(.82+.18*sin(minf(1.,t*2.2)*PI*.5))
	return absf(Vector2(q.x,q.z).length()-r) < (15. if t>.94 else 7.)

## A wingman's aim: its flank on her side, just off the shell (the shell's solid: a point inside it is never in sight).
const AIM_UP := 55.
func boss_pick(eye: Vector3, r: float) -> Dictionary:
	if dead or not in_arena(eye):
		return {}
	# (one of sixteen points round it: the same one while she stands about there, or each look would be a new target to react to)
	var turn := snappedf(atan2(eye.x-BASE.x,eye.z-BASE.z),TAU/16.)
	var at := BASE+Vector3.UP*AIM_UP+Vector3(sin(turn),0.,cos(turn))*66.
	if at.distance_to(eye)>r or space.ray(eye,at).is_finite():
		return {}
	return {"def": _sup, "kind": "tank", "alive": true, "detached": true, "pos": at}

func round_hit(point: Vector3) -> void:
	if dead or not _shell(point):
		return
	if authority:
		if ai_round:
			_damage(1,SHOT_AI)  # (what frees a held mate is _cover's, not every stray round of theirs)
			return
		_damage(1)
		if is_instance_valid(Game.player):
			_assist(Game.player.slot,1)
	else:
		pending += 1
		impact = point

func _damage(n: int, each := SHOT) -> void:
	if dead:
		return
	hp = maxi(hp-n*each,0)
	_sup.hp = hp
	wound = .4
	dirty = true
	if hp == 0:
		_die_off()

func _die_off() -> void:
	if dead:
		return
	dead = true
	pending = 0
	for arm in arms:
		arm.filaments.visible = false
		arm.who = null
		arm.warned = false
		arm.state = "fall"
		arm.t = 0.
		arm.from = arm.curve
	_sound_at("howl",BASE+Vector3.UP*81.,1.,.55)
	if authority and Net.online():
		_sync()

func _sound_at(id: String, p: Vector3, db: float, pitch := 1.) -> void:
	if space._sound != null:
		space._sound.emit_at(id,p,db,980.,pitch)

func _sync() -> void:
	Net.send_fx("hv",Vector3(HEALTH,hp,0),Vector3(maximum,0,0))
	dirty = false

func _send(code: int, arm: Dictionary, p: Vector3) -> void:
	if authority and Net.online():
		Net.send_fx("hv",Vector3(code,arm.index,arm.who.slot if is_instance_valid(arm.who) else 0),p)

func net_fx(code: int, idx: int, s: int, b: Vector3) -> void:
	if code < ROUND:
		super(code,idx,s,b)
		return
	if authority:
		if code==STRUGGLE and not dead and idx>=0 and idx<arms.size():
			var caught := arms[idx]
			if caught.state=="grip" and not caught.closed and caught.who is RemotePilot and caught.who==_who(s) and _valid(caught.who) and not caught.who.pinned and not caught.who.downed:
				_resist(caught,int(b.x))
			return
		if code != ROUND or dead or idx < 1 or idx > 12 or not _shell(b):
			return
		var guest = _who(s)
		if not guest is RemotePilot or not _valid(guest):
			return
		var q := _torso(guest)
		var wall: Vector3 = space.ray(q,b)
		if wall.is_finite() and wall.distance_to(b)>18.:
			return
		var credit: Vector2 = budgets.get(s,Vector2(_t,12.))
		var count := minf(16.,credit.y+(_t-credit.x)*104.)
		var take := mini(idx,int(count))
		budgets[s] = Vector2(_t,count-take)
		if take > 0:
			_damage(take)
			_assist(s,take)
		return
	if code == HEALTH:
		maximum = maxi(1,int(b.x))
		if idx < hp:
			wound = .4
		hp = idx
		_sup.hp = hp
		if hp == 0:
			_die_off()
		return
	if dead or idx < 0 or idx >= arms.size():
		return
	var arm := arms[idx]
	match code:
		WINDUP:
			var victim = _who(s)
			if is_instance_valid(victim):
				_prepare(arm,victim,b.x>0.)
		THROW:
			_launch(arm,b)
		HOLD:
			arm.who = _who(s)
			if is_instance_valid(arm.who):
				_grab(arm)
		IMPACT:
			if is_instance_valid(Game.player) and s==Game.player.slot:
				_push(Game.player,b)
		PROGRESS:
			arm.escape = int(b.x)
		BREACH:
			_finish(arm)
		RELEASE:
			arm.saved = "rescue" if b.x>0. else ""
			_back(arm)

func _physics_process(dt: float) -> void:
	super(dt)
	if Net.online():
		sync_in -= dt
		if sync_in <= 0.:
			sync_in = .12
			if authority:
				if dirty or _t-last_sync>3.:
					_sync()
					last_sync = _t
			elif pending > 0:
				var n := mini(12,pending)
				Net.send_fx("hv",Vector3(ROUND,n,Net.my_slot),impact)
				pending -= n
	if wound>0.:
		wound = maxf(0.,wound-dt*2.8)
		_sup_mat.set_shader_parameter("wound",wound)
	if dead:
		if collapse < 1.:
			collapse = minf(1.,collapse+dt*.33)
			_sup_mat.set_shader_parameter("collapse",collapse)
			_expression(dt)
		return
	if not arms.is_empty() and (arms[0].state!="rest" or arms[1].state!="rest" or focus.length_squared()>.00001 or wound>0. or _tickn%10==0):
		_expression(dt)
	if not authority:
		return
	attack_in -= dt
	if attack_in>0.:
		return
	attack_in = .24
	var arm := arms[next_arm]
	if arm.state != "rest":
		return
	var best = null
	var cost := INF
	for who in _mechs:
		if who==Game.player and Game.last_resort!=null and Game.last_resort.crushing():
			continue
		if not _valid(who) or who.pinned or who.downed or arms[1-next_arm].who == who:
			continue
		var target := _torso(who)
		var score := target.distance_to(arm.root)
		if score > MAX_REACH:
			continue
		if who.slot == last_slot:
			score += 310.
		if who is Wingman:
			score += 420.
		if score < cost and _clear(target):
			best = who
			cost = score
	if best != null:
		last_slot = best.slot
		_prepare(arm,best,attacks%3 == 1 or (hp<maximum*.33 and attacks%3==2))
		next_arm = 1-next_arm
		attacks += 1
		attack_in = 2.55 if hp<maximum*.45 else 3.55

func _valid(who) -> bool:
	return is_instance_valid(who) and who.alive and who.phase == "mech" and in_arena(who.pos)

func _clear(target: Vector3) -> bool:
	var radial := Vector3(target.x,0,target.z-BASE.z).normalized()
	return not space.ray(BASE+radial*62.+Vector3.UP*89.,target).is_finite()

func _prepare(arm: Dictionary, who, heavy: bool) -> void:
	arm.who = who
	arm.heavy = heavy
	arm.state = "aim"
	arm.t = 0.
	arm.warned = true
	arm.aim = _torso(who)
	arm.hit = {}
	arm.saved = ""
	arm.escape = 0
	arm.closed = false
	_send(WINDUP,arm,Vector3(1 if heavy else 0,0,0))
	if who == Game.player:
		_warn_tone()
	_sound_at("strain",arm.tip,-3.,.68 if heavy else .99)

func _launch(arm: Dictionary, at: Vector3) -> void:
	arm.aim = at
	arm.state = "strike"
	arm.t = 0.
	arm.from = arm.curve
	_send(THROW,arm,at)
	_sound_at("whip",at,-2.,.78 if arm.heavy else .97)

func _breach_mesh() -> MultiMeshInstance3D:
	var tube := CylinderMesh.new()
	tube.cap_top = false
	tube.cap_bottom = false
	tube.rings = 34
	tube.radial_segments = 8
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = tube
	batch.instance_count = 12
	for i in 12:
		batch.set_instance_transform(i,Transform3D.IDENTITY)
	batch.custom_aabb = AABB(Vector3(-16,-16,-16),Vector3.ONE*32.)
	var node := MultiMeshInstance3D.new()
	node.multimesh = batch
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/spire_breach.gdshader")
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visible = false
	var flare := OmniLight3D.new()
	flare.light_color = Color(1.,.32,.075)
	flare.omni_range = 26.
	flare.omni_attenuation = .72
	node.add_child(flare)
	Game.world_root.add_child(node)
	return node

func _infiltrate(arm: Dictionary, target: Vector3, t: float) -> void:
	var node: MultiMeshInstance3D = arm.filaments
	if t<.74:
		return
	if not node.visible:
		node.visible = true
		_sound_at("chitter",target,-3.,.62)
	var fraction := clampf((t-.74)/(CRUSH_TIME-.74),0.,1.)
	var basis := Basis(Vector3.UP,float(arm.who.yaw))
	var starts := PackedVector3Array()
	for i in 12:
		var knot: Vector3 = arm.curve[64-i*2]
		starts.append(basis.transposed()*(knot-target))
	node.transform = Transform3D(basis,target)
	node.material_override.set_shader_parameter("root",starts)
	node.material_override.set_shader_parameter("breach",fraction)
	node.get_child(0).light_energy = fraction*(4.1+1.4*sin(t*14.))+(7. if arm.closed else 0.)

func _push(who, force: Vector3) -> void:
	if who is RemotePilot:
		Net.send_fx("hv",Vector3(IMPACT,0,who.slot),force)
		return
	if not (who is Wingman or who is PilotMech):
		return
	if (who is PilotMech and who.grounded) or (who is Wingman and who.agl<2.):
		who.stun(.96,"swipe",force)
	who.vel += force
	if who == Game.player:
		who.jolt.emit(1.83)

func _sweep(arm: Dictionary, old: Vector3) -> void:
	var dir: Vector3 = arm.tip-old
	dir.y = 0.
	var shove := dir.normalized()*54.+Vector3.UP*8.
	for mech in _mechs:
		if not _valid(mech) or arm.hit.has(mech.slot):
			continue
		var chest := _torso(mech)
		if chest.distance_to(Geometry3D.get_closest_point_to_segment(chest,old,arm.tip))>=19. or not _clear(chest):
			continue
		arm.hit[mech.slot] = true
		_push(mech,shove)
		_hurt(mech,"torso",SLAP,"spire_sweep")
		slaps += 1
		_sound_at("seal",chest,-2.,1.28)

# All contributions go through one host-owned release path. The held
# pilot's rifle cannot rescue them. Each assist requires actual shell hits.
func _assist(slot: int, hits: int) -> void:
	for arm in arms:
		if arm.state=="grip" and not arm.closed and is_instance_valid(arm.who) and arm.who.slot!=slot:
			_progress(arm,hits,"cover")

func _progress(arm: Dictionary, strength: int, method: String) -> void:
	arm.escape = mini(8,arm.escape+strength)
	if arm.escape==8:
		arm.saved = method
		_back(arm)
	elif Net.online():
		_send(PROGRESS,arm,Vector3(arm.escape,0,0))

func _resist(arm: Dictionary, action: int) -> void:
	if action==2:
		if arm.t-arm.last_cut < .32:
			return
		arm.last_cut = arm.t
		_progress(arm,4,"blade")
	elif absi(action)==1 and arm.t-arm.last_move>=.105:
		if arm.last_dir!=0 and arm.last_dir!=action:
			arm.last_move = arm.t
			_progress(arm,2,"strafe")
		arm.last_dir = action

func _input_escape(arm: Dictionary) -> void:
	var pilot = arm.who
	if pilot!=Game.player or pilot.pinned or pilot.downed:
		return
	var key := float(pilot._axis("left","right","d"))
	var move := int(signf(key)) if absf(key)>.52 else 0
	var action := 0
	if move!=0 and move!=arm.direction and arm.t-arm.sent_at>.105:
		arm.direction = move
		arm.sent_at = arm.t
		action = move
	var sword = Game.sword
	if sword!=null:
		if sword.act!="" and sword.seq!=arm.seq and sword._edge()>0.:
			arm.seq = sword.seq
			action = 2
		elif sword.act2!="" and sword.seq2!=arm.seq2 and sword._edge2()>0.:
			arm.seq2 = sword.seq2
			action = 2
	if action!=0:
		if authority:
			_resist(arm,action)
		else:
			Net.send_fx("hv",Vector3(STRUGGLE,arm.index,Net.my_slot),Vector3(action,0,0))

# A nearby free rifle can peel the outer loop off a wingmate. Check
# the muzzle's line of fire, cooldown and magazine before each round.
func _cover(arm: Dictionary) -> void:
	if arm.t<arm.help_at:
		return
	arm.help_at = arm.t+.12
	var at: Vector3 = arm.curve[28]
	for w in _mechs:
		if not w is Wingman or w.story_park or w==arm.who or not _valid(w) or w.downed or w.pinned or w.held_by!=null:
			continue
		if w.pos.distance_to(arm.who.pos)>130. or arms[1-arm.index].who==w or not is_instance_valid(w.model):
			continue
		for i in 2:
			if w._cool[i]>0. or w._reload[i]>0. or w.ammo.rifle[i]<=0 or w.shield_arm==i or w.parts["l_arm" if i==0 else "r_arm"]<=0.:
				continue
			if w.model.holster_arm[i] or (w.model.hand_sword & (1<<i))!=0:
				continue
			var muzzle: Vector3 = w.model.rifle_muzzle(i,false)+Game.origin
			var local: Vector3 = w.hull_basis().inverse()*muzzle.direction_to(at)
			if not Weapons.arc_ok(local,false,w.noe,w.yaw_limit()) or space.ray(muzzle,at).is_finite():
				continue
			w.model.fire_rifle(i,true)
			w._cool[i] = .11
			w.ammo.rifle[i] -= 1
			w.shots += 1
			Game.weapons.wingman_fire(muzzle,at,0.,w.slot)
			_progress(arm,1,"wing")
			return

func _finish(arm: Dictionary) -> void:
	if arm.closed or arm.state!="grip":
		return
	arm.closed = true
	crushes += 1
	_sound_at("whip",arm.aim,1.,.57)
	if authority:
		_send(BREACH,arm,arm.aim)
		_hurt(arm.who,"torso",CRUSH,"spire_breach")
	if arm.who==Game.player:
		Game.player.jolt.emit(1.74)

func _grab(arm: Dictionary) -> void:
	arm.state = "grip"
	arm.t = 0.
	arm.warned = false
	arm.closed = false
	arm.last_dir = 0
	arm.direction = 0
	arm.sent_at = -1.
	arm.last_move = -1.
	arm.last_cut = -1.
	arm.seq = -1
	arm.seq2 = -1
	arm.help_at = 1.72
	arm.filaments.multimesh.visible_instance_count = -1
	if arm.who==Game.player:
		bind_canopy()
		if is_instance_valid(canopy):
			canopy.capture(arm)
	_send(HOLD,arm,arm.aim)
	_sound_at("strain",arm.aim,-2.,.74)
	grabs += 1
	if authority:
		_hurt(arm.who,"torso",GRIP,"spire_breach")

func _back(arm: Dictionary) -> void:
	if arm.state=="back" or arm.state=="fall":
		return
	arm.filaments.visible = false
	if arm.saved!="":
		_sound_at("seal",arm.tip,-2.,1.55)
	_send(RELEASE,arm,Vector3(1. if arm.saved!="" else 0.,0,0))
	arm.state = "back"
	arm.from = arm.curve
	arm.t = 0.
	arm.who = null
	arm.warned = false

func _tail_tick(arm: Dictionary, dt: float) -> void:
	if not arm.has("index"):
		super(arm,dt)
		return
	var who = arm.who
	var old: Vector3 = arm.tip
	arm.t += dt
	var t := float(arm.t)
	if arm.state == "rest":
		var camera := get_viewport().get_camera_3d()
		if not camera or not in_arena(camera.global_position+Game.origin):
			return
	if arm.state in ["aim","strike","grip"] and not _valid(who):
		_back(arm)
		return
	match arm.state:
		"rest":
			arm.curve = _coil(arm,0.)
			arm.pull = 0.
		"aim":
			var duration := 1.85 if arm.heavy else 1.22
			if t < duration-.35:
				arm.aim = _torso(who)
			arm.pull = smoothstep(0.,duration,t)
			arm.curve = _coil(arm,arm.pull)
			_pose(arm)
			if authority and t>=duration:
				_launch(arm,arm.aim)
			return
		"strike":
			var u := clampf(t/(.46 if arm.heavy else .57),0.,1.)
			var dest: Vector3 = arm.aim
			var target := _torso(who)
			var path := _extension(arm,dest,smoothstep(.47,.97,u),0.)
			var reach := u if arm.heavy else minf(1.,u/.65)
			arm.curve = _blend_cord(arm.from,path,reach,.23)
			_pose(arm)
			if not authority:
				return
			if not arm.heavy and u>=.55 and old.distance_squared_to(arm.tip)>.0001:
				_sweep(arm,old)
			if u>=1.:
				if arm.heavy and target.distance_to(dest)<18. and _clear(target):
					_grab(arm)
				else:
					_back(arm)
			return
		"grip":
			if who==Game.player and Game.last_resort!=null and Game.last_resort.crush_kind=="superior":
				arm.closed = true
				arm.filaments.visible = false
				return
			var target := _torso(who)
			if authority and (t>=CRUSH_TIME+.45 or target.distance_to(arm.aim)>BREAK_RANGE or not _clear(target)):
				if not arm.closed:
					arm.saved = "clear"
				_back(arm)
				return
			var anchor := (arm.aim as Vector3).lerp(target,smoothstep(0.,.15,t))
			arm.curve = _extension(arm,anchor,0.,smoothstep(0.,.74,t))
			# Apply resistance on the machine that owns movement. Never move a
			# remote proxy or bypass voxel collision. A powered dash still works.
			if (who is PilotMech and not who.boosting and who._dash_t<=0.) or (authority and who is Wingman):
				var stretch: Vector3 = target-arm.aim
				stretch.y = 0.
				var force := smoothstep(.16,.8,t)
				var drag := exp(-dt*15.*force)
				# Soft tether outside the first few metres of slack. Apply it
				# before drag so walking against it settles short of break range.
				who.vel -= (stretch-stretch.limit_length(6.))*dt*force*9.
				who.vel.x *= drag
				who.vel.z *= drag
			if not arm.closed:
				_input_escape(arm)
				if authority and arm.state=="grip":
					_cover(arm)
				if arm.state!="grip":
					return
				if authority and t>=CRUSH_TIME:
					_finish(arm)
			_infiltrate(arm,target,t)
		"back":
			arm.pull = 1.-smoothstep(0.,.92,t)
			arm.curve = _blend_cord(arm.from,_coil(arm,0.),t/1.26,.17)
			if t>1.26:
				arm.state = "rest"
				arm.heavy = false
		"fall":
			var p: PackedVector3Array = arm.from.duplicate()
			for j in 65:
				var u := j/64.
				var floor_pt := BASE+Vector3(float(arm.side)*(12.+79.*u),124.*pow(1.-u,1.94),11.+45.*u)
				p[j] = p[j].lerp(floor_pt,smoothstep(u*.23,1.88,t))
			arm.curve = p
			arm.pull = 0.
			if t>=2.:
				arm.alive = false
				arm.mi.visible = false
				arm.palm.visible = false
				return
	_pose(arm)

func draw_hud(ci: CanvasItem, f: Font, w: float, h: float) -> void:
	super(ci,f,w,h)
	if not is_instance_valid(Game.player) or not in_arena(Game.player.pos) or (dead and collapse>=1.):
		return
	var width := minf(w*.39,560.)
	var x := roundf((w-width)*.5)
	var y := maxf(roundf(h*.123),240.)  # (under the radio panel: HUD _radio_box, 80 to 212)
	var accent := Color("fd835b").lerp(Color.WHITE,wound)
	var label := ""
	var hold := {}
	for arm in arms:
		if arm.state=="grip" and (hold.is_empty() or arm.who==Game.player):
			hold = arm
		if arm.who == Game.player:
			if arm.state in ["aim","strike"]:
				label = "COIL LOCK    /    EVADE" if arm.heavy else "INCOMING SWEEP"
	ci.draw_rect(Rect2(x-8,y-22,width+16,38),Color(.012,.03,.048,.89))
	ci.draw_string(f,Vector2(x,y-5),"BETA   /   SUPERIOR",HORIZONTAL_ALIGNMENT_LEFT,width,15,Color.WHITE)
	ci.draw_string(f,Vector2(x,y-5),"%d  /  %d"%[hp,maximum],HORIZONTAL_ALIGNMENT_RIGHT,width,14,accent)
	ci.draw_rect(Rect2(x,y,width,8),Color("422a2d"))
	ci.draw_rect(Rect2(x,y,width*float(hp)/maximum,8),accent)
	for i in range(1,12):
		ci.draw_rect(Rect2(x+floorf(width*i/12.),y,2,8),Color("081923"))
	if not hold.is_empty() and is_instance_valid(hold.who):
		var text := "ALTERNATE LEFT / RIGHT   OR   CUT WITH BLADE" if hold.who==Game.player else "FIRE AT SUPERIOR   /   FREE TSF %02d"%hold.who.slot
		if hold.closed:
			text = "ARMOUR BREACHED"
		ci.draw_rect(Rect2(x-8,y+18,width+16,48),Color(.012,.026,.042,.93))
		ci.draw_string(f,Vector2(x,y+35),text,HORIZONTAL_ALIGNMENT_CENTER,width,14,Color("ffca93"))
		for row in 2:
			var amount := minf(1.,hold.t/CRUSH_TIME) if row==0 else float(hold.escape)/8.
			var yy := y+40.+row*11.
			ci.draw_string(f,Vector2(x,yy+8.),"BREACH" if row==0 else "ESCAPE",HORIZONTAL_ALIGNMENT_LEFT,66.,11,Color.WHITE)
			ci.draw_rect(Rect2(x+63,yy,width-63,7),Color("263239"))
			ci.draw_rect(Rect2(x+63,yy,(width-63)*amount,7),accent if row==0 else Color("52edd2"))
	elif not label.is_empty():
		ci.draw_rect(Rect2(x+width*.5-137.,y+19.,274.,24.),Color(.018,.04,.075,.9))
		ci.draw_string(f,Vector2(x,y+36.),label,HORIZONTAL_ALIGNMENT_CENTER,width,15,Color("ffb783") if label!="INCOMING SWEEP" else accent)
