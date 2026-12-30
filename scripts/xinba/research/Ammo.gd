extends RefCounted
## The selection belongs to this local NDIV profile, independent of campaigns.
const FILE := "user://Xinba_Shell_400.cfg"
const SPEED := 1100.0
const AP_DAMAGE := 82.5
const AP_PEN := 100.0

static func arm_ap(_host,t:Dictionary,gain:float)->void:
	t.xb_ap120=true
	t.pen=AP_PEN
	t.dmg=AP_DAMAGE*gain
const RADIUS := 28.0
const HE_DAMAGE := 40.0
const MODES := ["AP","HE","CAN"]
const OPEN_AT := 35.0
const CARRIER_SPEED := 525.0
const PELLET_COUNT := 46
const CARRIER_DAMAGE := 30.0
const PELLET_DAMAGE := 4.0
const PELLET_SPEED := 900.0
const PELLET_LIFE := .48
const MAX_SLOPE:=.077
var scatter_rng:=RandomNumberGenerator.new()
var carrier_mesh:SphereMesh
var bursts:Array[Dictionary]=[]
var mode := "AP"
var flying: Array[Dictionary] = []

func _init() -> void:
	scatter_rng.randomize()
	var cfg := ConfigFile.new()
	if cfg.load(FILE)==OK:
		var saved=cfg.get_value("ammo","mode","AP")
		if saved in MODES:mode=saved

func choose(value: String) -> bool:
	if value not in MODES:return false
	if value==mode:return true
	var cfg := ConfigFile.new()
	cfg.set_value("ammo","mode",value)
	if cfg.save(FILE)!=OK:return false
	mode=value
	return true

# The alternate dictionary is swapped by G and can be replaced on resupply.
# Bind the live shell by its physical barrel. Keep magazine, reload and aim untouched.
const LABEL_ZH={"AP":"穿甲弹","HE":"高爆弹","CAN":"霰弹"}
const LABEL_EN={"AP":"APFSDS","HE":"HE","CAN":"CAN"}

const EMPTY:={}
const NAMES_ZH={"AP":"AC 120mm 穿甲弹","HE":"AC 120mm 高爆弹","CAN":"AC 120mm 霰弹"}
const NAMES_EN={"AP":"AC 120mm APFSDS","HE":"AC 120mm HE","CAN":"AC 120mm CAN"}
func bind_shell(g:Dictionary,en:bool)->void:
	if g.is_empty():return
	if g.get("xb_t4",false):
		var display:String=(NAMES_EN if en else NAMES_ZH)[mode]
		if g.name!=display:g.name=display
		return
	var sub:Dictionary=g if g.get("slug",false) else g.get("alt",EMPTY)
	if not sub.get("slug",false) or not is_equal_approx(float(sub.get("cal",0.)),2.4):return
	var title:String=(NAMES_EN if en else NAMES_ZH)[mode]
	if sub.get("name","")!=title:sub.name=title

# The projectile kind, not the current HUD page or a localized string, identifies
# the live barrel if the controller has already restored the primary dictionary.
func fired_barrel(g:Dictionary,t:Dictionary)->Dictionary:
	if not t.get("slug",false) or not is_equal_approx(float(t.get("cal",0.)),2.4):return g
	var sub:Dictionary=g.get("alt",{})
	return sub if not g.get("slug",false) and sub.get("slug",false) else g

func fire(host) -> void:
	var sc=host.sc
	var w=host.guns
	if w.last_slot not in ["arms","pintles"] or not is_instance_valid(sc.player):return
	var bank=w.guns.get(w.last_slot,[])
	var idx:=int(w.last_gun)
	if idx<0 or idx>=bank.size() or w._tracers.is_empty():return
	var gun:Dictionary=fired_barrel(bank[idx],w._tracers.back())
	var slug:bool=gun.get("slug",false) and is_equal_approx(float(gun.get("cal",0)),2.4)
	var main:bool=str(gun.get("calibre","")).strip_edges().to_lower().replace(" ","")=="120mm"
	if not slug and not main:return
	convert_round(host,gun,w._tracers.back(),idx)

func convert_round(host,gun:Dictionary,t:Dictionary,station:int)->void:
	var sc=host.sc
	var w=host.guns
	var slug:bool=gun.get("slug",false) and is_equal_approx(float(gun.get("cal",0)),2.4)
	# A settings change and a trigger can occur during the same tick.
	bind_shell(gun,host.get_parent().account.data.en)
	var idx:=station
	if not t.get("mine",false) or t.get("by",-1)!=sc.player.slot or t.get("age",-1)!=0 or t.get("dmg",0)<=0 or t.get("life",0)<=0:return
	if slug and not t.get("slug",false):return
	if t.vel.is_zero_approx() or not host.hit._enabled(sc):return
	# Preserve the emitted round, its muzzle, pool and owner. The dedicated
	# 120 mm gun normally emits an ordinary rifle round despite its label.
	if not slug:
		native_ap(t)
	var gain:=float(gun.get("gs",{}).get("xb_damage",1.))
	var bonus:=float(gun.get("gs",{}).get("xb_bonus",0.))
	if mode=="AP":arm_ap(host,t,gain)
	var damage:float=PELLET_DAMAGE*gain if mode=="CAN" else (HE_DAMAGE*gain if mode=="HE" else t.dmg)
	if host.verbose:print("SHELL120 ",mode," ","aux" if station>=4 else w.last_slot," ",idx," damage=",damage," speed=",t.vel.length()," radius=",RADIUS if mode=="HE" else 0.0," slug=",t.slug," name=",gun.name)
	if mode=="AP":
		needle(host,t)
		return
	# Replace the native AP tracer before it can hit. CAN has its own
	# moving shell. A direct hit consumes it before the pellet stage.
	if mode=="CAN":
		canister(host,t.start,t.vel,int(t.by),true,0,0,gain,bonus)
	else:
		flying.append({"p":t.start,"v":t.vel,"left":float(t.life),"damage":damage,"owner":int(t.by)})
	t.life=0.0
	t.dmg=0.0
	t.pen=0.0
	t.splash=0.0
	host.prepare_fx()

# One swept projectile per trigger. Both render and collision use simulation
# coordinates under world_root. Only the host opens a live round in co-op.
func canister(host,p:Vector3,v:Vector3,owner:int,live:bool,seq:=0,hand:=0,gain:=1.,bonus:=0.)->Vector3:
	if not p.is_finite() or not v.is_finite() or v.is_zero_approx():return p
	var d:=v.normalized()
	host.prepare_fx()
	var body:MeshInstance3D
	if is_instance_valid(host.effects) and DisplayServer.get_name()!="headless":
		if not carrier_mesh:
			carrier_mesh=SphereMesh.new()
			carrier_mesh.radius=.145
			carrier_mesh.height=1.08
			carrier_mesh.radial_segments=10
			carrier_mesh.rings=5
			var mat:=StandardMaterial3D.new()
			mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_color=Color(1.,.86,.44)
			carrier_mesh.material=mat
		body=MeshInstance3D.new()
		body.mesh=carrier_mesh
		body.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.transform=Transform3D(host.effects._axis(d),p)
		host.effects.add_child(body)
	bursts.append({"gain":gain,"bonus":bonus,"start":p,"p":p,"dir":d,"distance":0.,"owner":owner,"live":live,
		"seq":seq,"hand":hand,"body":body,"age":0.,"frame":Engine.get_physics_frames()})
	if host.verbose:print("CAN carrier ",owner,"/",seq," live=",live," from=",p," dir=",d," visible=",is_instance_valid(body))
	return p+d*OPEN_AT

func _retire(b:Dictionary)->void:
	if is_instance_valid(b.body):
		b.body.visible=false
		b.body.queue_free()

func clear_canisters()->void:
	for b in bursts:_retire(b)
	bursts.clear()

func _move(host,b:Dictionary,to:Vector3)->void:
	if is_instance_valid(b.body):b.body.position=to
	if is_instance_valid(host.effects):
		host.effects._line(b.p,to,.065,Color(1.,.65,.17,.88),.032)
	b.p=to

func release(host,dt:float)->void:
	for i in range(bursts.size()-1,-1,-1):
		var b:Dictionary=bursts[i]
		if b.frame==Engine.get_physics_frames():continue
		b.age+=dt
		if not b.live and b.age>.75:
			_retire(b)
			bursts.remove_at(i)
			continue
		var step:=minf(CARRIER_SPEED*(1.+float(b.bonus))*dt,OPEN_AT-b.distance)
		if step<=0.:continue
		var distance:float=b.distance+step
		var open:=distance>=OPEN_AT-.0001
		if b.live:
			var res:Dictionary=host.hit.impact(host.sc,b.p,b.dir,step)
			if not res.ok:
				_retire(b)
				bursts.remove_at(i)
				continue
			host.hit.trace_heavy(host.sc,b.p,b.dir,res)
			if res.did_hit:
				# A closed round is a single hit, never an additional cloud.
				_move(host,b,res.point)
				bursts.remove_at(i)
				if b.seq>0:host.coop.can_open(b.owner,b.seq,b.hand,b.p,Vector3.ZERO)
				_contact(host,b,res)
				continue
		b.distance=distance
		_move(host,b,b.start+b.dir*distance)
		if not b.live:
			# Wait for the authoritative opening. Never invent a client hit.
			if open and is_instance_valid(b.body):b.body.visible=false
			continue
		if not open:continue
		bursts.remove_at(i)
		if b.seq>0:host.coop.can_open(b.owner,b.seq,b.hand,b.p,b.dir)
		_split(host,b)

func remote_open(host,owner:int,seq:int,at:Vector3,axis:Vector3)->void:
	for i in range(bursts.size()-1,-1,-1):
		var b:Dictionary=bursts[i]
		if b.live or b.owner!=owner or b.seq!=seq:continue
		if not at.is_finite() or not axis.is_finite():return
		if b.start.distance_to(at)>OPEN_AT+.1:return
		bursts.remove_at(i)
		if b.start.distance_squared_to(at)>b.distance*b.distance:_move(host,b,at)
		b.p=at
		# Zero axis on a host impact means this round stopped while closed.
		if axis.is_zero_approx():
			_contact(host,b,{})
			return
		b.dir=axis.normalized()
		_split(host,b)
		return

func _contact(host,b:Dictionary,res:Dictionary)->void:
	_retire(b)
	var fx=host.effects
	if is_instance_valid(fx):
		fx._puff(fx.FLARE,b.p,.4,1.6,Color(1.,.72,.32,.86),.065)
		fx._puff(fx.SMOKE,b.p,.35,1.7,Color(.5,.46,.38,.27),.14)
	if host.verbose:print("CAN closed contact owner=",b.owner," live=",b.live," at=",b.p," travel=",b.start.distance_to(b.p)," seq=",b.seq)
	if b.live:preload("res://scripts/xinba/research/HiveContact.gd").apply(res)
	if not b.live or res.get("terrain",false):return
	var heavy=res.get("direct_heavy")
	var fort=res.get("direct_fort")
	var mine:bool=b.owner==host.sc.player.slot
	if is_instance_valid(heavy):
		host.hit.owned_hit(heavy,res.heavy_part,CARRIER_DAMAGE*b.gain,b.p,b.dir,mine,b.owner)
		if heavy.hp<=0.:heavy.set_meta("_xb_owner",b.owner)
	elif is_instance_valid(fort):
		host.hit.owned_hit(fort,res.get("fort_part",{"hide":true}),CARRIER_DAMAGE*b.gain,b.p,b.dir,mine,b.owner)
		if fort.dead:fort.set_meta("_xb_owner",b.owner)
	elif res.has("direct_variant"):
		host.hit.variants.damage(host.sc,res.direct_variant,res.variant_part,CARRIER_DAMAGE*b.gain,b.p,b.dir,b.owner)
	elif res.has("direct_body"):
		var sw=host.sc.swarm
		if sw.balive(res.direct_body):
			var before:Vector3=sw.hit_point
			sw.hit_point=b.p
			sw.hit(res.direct_body,CARRIER_DAMAGE*b.gain,b.start,b.owner,b.p)
			sw.hit_point=before

func _spray(d:Vector3,salt:int)->Array[Vector3]:
	var stream:=RandomNumberGenerator.new()
	stream.seed=salt
	var side:=d.cross(Vector3.UP if absf(d.y)<.999 else Vector3.RIGHT).normalized()
	var up:=side.cross(d)
	var dirs:Array[Vector3]=[d]
	var points:PackedVector2Array=PackedVector2Array([Vector2.ZERO])
	# Stratify by area, randomise bearing, and retry near-coincident pairs.
	for j in range(1,PELLET_COUNT):
		var radius:=sqrt((j-stream.randf()*.97)/(PELLET_COUNT-1.))
		var point:=Vector2.ZERO
		for attempt in 8:
			point=Vector2.from_angle(stream.randf()*TAU)*radius
			var near:=false
			for old in points:
				if old.distance_squared_to(point)<.009:
					near=true
					break
			if not near:break
		points.append(point)
		dirs.append((d+(side*point.x+up*point.y)*MAX_SLOPE).normalized())
	return dirs

func _split(host,b:Dictionary)->void:
	_retire(b)
	var d:Vector3=b.dir
	var fx=host.effects
	if is_instance_valid(fx):
		fx._puff(fx.FLARE,b.p,1.6,3.0,Color(1.,.77,.34,.88),.068)
		fx._loop(b.p,d,.25,1.85,Color(1.,.56,.18,.76),.084)
		fx._puff(fx.SMOKE,b.p,.45,2.7,Color(.5,.46,.38,.27),.16)
	# Client replicas receive the same epoch, seat and shot serial as the host.
	var salt:=hash([int(host.coop.epoch),int(b.owner),int(b.seq)]) if b.seq>0 else scatter_rng.randi()
	var dirs:=_spray(d,salt)
	for ray in dirs:
		host.guns._spawn(b.p,ray*PELLET_SPEED*(1.+b.bonus),PELLET_DAMAGE*b.gain if b.live else 0.,0.,.65,b.live,b.owner,Color(1.,.78,.36),PELLET_LIFE,0.,false)
	if host.verbose:print("SHELL120 CAN release owner=",b.owner," live=",b.live," count=",dirs.size()," origin=",b.p," dir=",d," travel=",b.start.distance_to(b.p)," age=",b.age," seq=",b.seq)

func advance(host,dt:float) -> void:
	if flying.is_empty():return
	for i in range(flying.size()-1,-1,-1):
		var a:Dictionary=flying[i]
		var step:=minf(dt,a.left)
		a.left-=step
		a.v.y-=9.8*step
		var dir:Vector3=a.v.normalized()
		var res:Dictionary=host.hit.impact(host.sc,a.p,dir,a.v.length()*step)
		host.hit.trace_heavy(host.sc,a.p,dir,res)
		if not res.ok:
			flying.remove_at(i)
			continue
		if is_instance_valid(host.effects):
			host.effects._line(a.p,res.point,0.068,Color(1.0,0.73,0.32,0.85),0.038)
		a.p=res.point
		if a.left<=0.00001 or res.did_hit:flying.remove_at(i)
		if not res.did_hit:continue
		blast(host,a,res,dir)
		he_fx(host,a.p,a.v)
		if host.verbose:print("SHELL120 BURST ",a.p," damage=",a.damage," radius=",RADIUS," terrain=",res.terrain)

func he_fx(host,at:Vector3,v:Vector3)->void:
	if host.guns.has_method("xb_he_fx"):host.guns.xb_he_fx(at,v)
	else:host.guns._ap_blast(at,v.normalized(),1.0,v)

# Follow the live projectile and its own swept trajectory, without a second collision query.
var trails:Array[Dictionary]=[]
func needle(host,t:Dictionary)->void:
	if DisplayServer.get_name()=="headless":return
	host.prepare_fx()
	if not is_instance_valid(host.effects):return
	if trails.size()>=48:trails.pop_front()
	trails.append({"t":t,"start":t.start,"prev":t.start,"age":-1.,"slot":t.slot})

# 0.7.10 can leave remote visual-only tracer dictionaries at their muzzle.
# Keep a render-only path outside the projectile list. No client hit tests,
# score changes, terrain bursts or messages back to the server.
func remote_ap(host,slot:int,seq:int,p:Vector3,v:Vector3)->void:
	if DisplayServer.get_name()=="headless":return
	needle(host,{"slot":slot,"seq":seq,"start":p,"pos":p,"vel":v,"life":2.2,"age":0.,"slug":true,"replica":true})

func stop_ap(slot:int,seq:int)->void:
	for i in range(trails.size()-1,-1,-1):
		var a:Dictionary=trails[i]
		if a.slot==slot and a.t.get("replica",false) and a.t.seq==seq:trails.remove_at(i)

func trail_step(host)->void:
	for i in range(trails.size()-1,-1,-1):
		var a:Dictionary=trails[i]
		var t:Dictionary=a.t
		if t.get("life",0.)<=0. or not t.get("slug",false) or t.get("blown",false) or t.start!=a.start or t.slot!=a.slot or t.age<a.age or not is_instance_valid(host.effects):
			trails.remove_at(i)
			continue
		if t.get("replica",false):
			var dt:=minf(host.get_physics_process_delta_time(),t.life)
			t.vel.y-=9.8*dt
			t.pos+=t.vel*dt
			t.life-=dt
			t.age+=dt
			if t.pos.y<=host.get_node("/root/Terrain").ground(t.pos):
				trails.remove_at(i)
				continue
		if t.age==a.age:continue
		a.age=t.age
		var end:Vector3=t.pos
		var delta:Vector3=end-a.prev
		if delta.length_squared()>.04 and delta.length_squared()<10000.:
			host.effects._line(a.prev,end,.072,Color(1.,.84,.48,.91),.066)
		a.prev=end

func native_ap(t:Dictionary)->void:
	t.vel=t.vel.normalized()*SPEED
	t.merge({"slug":true,"cal":2.4,"heavy":true,"dmg":AP_DAMAGE,"pen":AP_PEN,"splash":0.0,"sc":1.56,"life":2.2,"max":2.2,"big":false,"blown":false},true)

func blast(host,a:Dictionary,res:Dictionary,dir:Vector3)->void:
	preload("res://scripts/xinba/research/HiveContact.gd").apply(res)
	var sw=host.sc.swarm
	var before:Vector3=sw.hit_point
	var body:Dictionary=res.get("direct_body",{})
	var hp:float=sw.bhp(body) if not body.is_empty() and sw.balive(body) else 0.
	preload("res://scripts/xinba/research/BlastParts.gd").splash(host.sc,a.p,RADIUS,a.damage,a.owner,res,dir)
	if hp>0.0 and sw.balive(body) and sw.bhp(body)==hp:
		sw.hit_point=a.p
		sw.hit(body,a.damage,a.p-dir*2.,a.owner,a.p)
	sw.hit_point=before
