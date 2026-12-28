extends Node
## A sortie owns one command budget. Only its host can commit orders.
## Peers receive bounded snapshots, never calls to issue an order.
const Effects=preload("res://scripts/xinba/research/TacEffects.gd")
const Screen=preload("res://scripts/xinba/research/TacDisplay.gd")
const BARRAGE:=0
const AL:=1
const DROP:=2
const FOLLOW:=3
const DEFEND:=4
const ETA:=[10.,10.,20.,0.,0.]
const COST:=[1,3,1,1,1]
const RACK_NEED:=0x58425246
const RACK_BALANCE:=0x58425247
var rack_seq:=0
var post
var _last_fee:=-1
var _fee_refresh:=0.
const LAST:=[4.,120.,15.,0.,0.]
const CD:=120.
const PERIOD:=300.
const EPS:=0.00001
const TAG:=0x584f5231
const BASE:=80
const ROW:=28
const LIMIT:=5 # One salvo, two overlapping AL areas, one drop, one defense post.
var air=preload("res://scripts/xinba/research/ALCloud.gd").new()
var xp
var net
var coop
var map
var screen
var fx
var scene
var session:=0
var received:=0
var solo:=false
var host:=false
var synced:=false
var clock:=0.
var points:=2
var recharge:=PERIOD
var deadlines:=[0.,0.,0.,0.,0.]
var used:=false
var zones:Dictionary={}
var serial:=0
var selected:=-1
var tip:=""
var tip_until:=0.
var epoch:=0
var sequence:=0
var pulse:=0.
var en:=false

func _ready()->void:
	# Build shared volume noise during loading, never on first airburst.
	air.prepare()
	xp=get_parent()
	net=xp.net
	net.sortie_ev.connect(_post_event)
	coop=xp.get_node("SpecialWeapons").coop
	map=xp.get_node("TacInput")
	map.bind(click,cancel)
	screen=Screen.new()
	screen.name="MapOrders"
	add_child(screen)
	screen.setup(self)
	var meter = preload("res://scripts/xinba/research/SupplyProgress.gd").new()
	meter.name="SupplyProgress"
	add_child(meter)
	process_physics_priority=50
	if coop.api:coop.api.peer_packet.connect(_receive)

func _dispose()->void:
	_formation_stop()
	post=null
	rack_seq=0
	_last_fee=-1
	_fee_refresh=0.
	air.clear()
	selected=-1
	synced=false
	session=0
	received=0
	host=false
	epoch=0
	sequence=0
	zones.clear()
	if fx!=null:fx.dispose()
	fx=null
	scene=null

func _exit_tree()->void:
	_dispose()

func _begin(sc)->void:
	_dispose()
	scene=sc
	session=sc.get_instance_id()
	solo=not net.online()
	host=solo or net.is_host()
	synced=host
	points=2
	used=false
	clock=0.
	serial=0
	recharge=PERIOD
	deadlines=[0.,0.,0.,0.,0.]
	pulse=0.
	tip_until=0.
	fx=Effects.new()
	fx.setup(xp,scene)

func _block_radio()->void:
	# Override the live radio allowance only. Keep the request payload and
	# mission-authored deliveries intact, including any scripted supply_drop.
	var story=scene.get("story")
	if not is_instance_valid(story):return
	var rs=story.get("rs")
	if not is_instance_valid(rs) or not rs.get("cfg") is Dictionary:return
	var req=rs.cfg.get("request")
	if req==null or (req is bool and not req):return
	if req is Dictionary and int(req.get("max",1))==0:return
	var local:Dictionary=rs.cfg.duplicate()
	var options:Dictionary=req.duplicate() if req is Dictionary else {}
	options["max"]=0
	local["request"]=options
	rs.cfg=local

func _physics_process(dt:float)->void:
	var sc=get_tree().current_scene
	if not is_instance_valid(sc) or not xp.combat or xp.results or xp.sortie!=sc.get_instance_id() or not sc.is_node_ready():
		if session!=0:_dispose()
		return
	if get_tree().paused or not is_instance_valid(sc.get("weapons")):return
	if session!=xp.sortie:_begin(sc)
	_block_radio()
	if not solo:
		if not net.online() or not net.in_sortie():
			_formation_stop()
			selected=-1
			return
		if not coop.active:
			if not host:synced=false
			pulse=0.
		elif epoch!=coop.epoch:
			epoch=coop.epoch
			rack_seq=0
			_last_fee=-1
			if is_instance_valid(fx.rs) and fx.rs.get("rack_fees") is Dictionary:
				fx.rs.rack_fees.clear()
				if host:
					for key in fx.rs.missile_units:send_missile_balance(key,0,0)
			sequence=0
			pulse=0.
			synced=host
		if not host and coop.active and epoch!=0:_send_fee(dt)
	if not is_instance_valid(post) and is_instance_valid(scene.get("world_root")):
		post=scene.world_root.get_node_or_null("OpRespawn")
	if is_instance_valid(post) and is_instance_valid(fx.rs) and fx.rs.has_method("post_tick"):
		fx.rs.post_tick(post,dt)
	if synced:
		if host:_formation_poll(dt)
		clock+=dt
		if host and clock+EPS>=recharge:
			var period:=_formation_period()
			var n:=1+floori((clock+EPS-recharge)/period)
			points+=n
			recharge+=n*period
			pulse=0.
		for k in zones.keys():
			var z:Dictionary=zones[k]
			var kind:int=z.kind
			if kind==DEFEND:continue
			var t:float=clock-z.due
			if not z.done and t>=-EPS:
				z.done=true
				fx.execute(kind,z.at)
				pulse=0.
			if t+EPS>=LAST[kind]:zones.erase(k)
		fx.tick(dt)
	if host and not solo:
		pulse-=dt
		if pulse<=0.:_publish()

func _process(_dt:float)->void:
	if session!=0 and not get_tree().paused:air.tick(xp.game.chaff,_dt)
	var open:bool=session!=0 and map.is_open() and not xp.results and not xp.board.expanded
	if open:
		en=xp.account.data.en
		screen.show_orders()
	elif screen.visible:
		screen.hide()
		cancel()

func cancel()->bool:
	var was:=selected>=0
	selected=-1
	tip_until=0.
	return was

func say(zh:String,eng:String)->void:
	tip=eng if en else zh
	tip_until=clock+2.4

func left(kind:int)->int:
	return maxi(0,ceili(deadlines[kind]-clock-EPS))

func allowed(kind:int)->bool:
	if kind<0 or kind>=5 or not host or not synced or session==0 or get_tree().paused or xp.results:return false
	if not solo and (not net.online() or not net.is_host() or not net.in_sortie()):return false
	return points>=COST[kind] and left(kind)==0 and (kind!=DROP or not used)

func click(pixel:Vector2)->bool:
	if not map.is_open() or not screen.visible or get_tree().paused:return false
	if screen.strip.has_point(pixel):
		var kind:int=screen.hit(pixel)
		if kind<0:return true
		if kind==selected:
			cancel()
			return true
		cancel()
		if not host:
			say("仅房主可下令","Host commands only")
		elif not allowed(kind):
			if kind==DROP and used:say("本局已呼叫空投","Airdrop already used")
			elif left(kind)>0:say("指令冷却中","Order on cooldown")
			elif points<COST[kind]:say("需要 %d 个命令点"%COST[kind],"Requires %d CP"%COST[kind])
		elif kind==FOLLOW:issue(FOLLOW,Vector3.ZERO)
		else:selected=kind
		return true
	if selected<0:return false
	var target=map.unproject(pixel)
	if target is Vector3:
		issue(selected,target)
	else:say("请在地图内选择位置","Select a point inside the map")
	return true

func issue(kind:int,at:Vector3)->bool:
	if not allowed(kind) or not at.is_finite() or scene!=get_tree().current_scene:return false
	if not fx.can_issue(kind,at):
		if kind>=FOLLOW:say("没有可受令的 AI 僚机","No available AI wingmen")
		else:say("此处无法呼叫支援","Support unavailable here")
		return false
	cancel()
	points-=COST[kind]
	deadlines[kind]=clock+CD
	serial+=1
	if kind==DROP:used=true
	if kind>=FOLLOW:
		for k in zones.keys():
			if zones[k].kind==DEFEND:zones.erase(k)
	if kind!=FOLLOW:zones[serial]={"kind":kind,"at":at,"due":clock+ETA[kind],"done":kind>=FOLLOW}
	if kind<FOLLOW:fx.prepare(kind,at)
	else:
		fx.execute(kind,at)
		if kind==FOLLOW:say("僚机正在编队跟随","AI forming up on leader")
		else:say("僚机正在前往防区","AI moving to defend")
	_publish()
	return true

func _publish()->void:
	if solo or not host or not coop.active or epoch!=coop.epoch or epoch==0:return
	pulse=1.
	sequence+=1
	var b:=PackedByteArray()
	b.resize(BASE+ROW*zones.size())
	b.encode_u32(0,TAG)
	b.encode_u32(4,epoch)
	b.encode_u32(8,sequence)
	b[12]=77
	b[13]=1 if used else 0
	b[14]=zones.size()
	b[15]=formation_tier+1
	b.encode_s64(16,points)
	b.encode_double(24,clock)
	b.encode_double(32,recharge)
	for i in 5:b.encode_double(40+8*i,deadlines[i])
	var j:=BASE
	for k in zones:
		var z:Dictionary=zones[k]
		b.encode_u32(j,k)
		b[j+4]=z.kind
		b.encode_double(j+8,z.due)
		for a in 3:b.encode_float(j+16+4*a,z.at[a])
		j+=ROW
	coop._broadcast(b)

# Only a completed stock FCP service emits opfix. The server resolves the
# sender's machine to its own nearest post instead of trusting a client index.
func _post_event(kind,event,slot)->void:
	if kind!="opfix" or not host or solo or session==0 or not event is Dictionary:return
	if not coop.active or not net.is_host() or not coop.members.has(slot) or slot==net.my_slot:return
	if not is_instance_valid(fx.rs) or not fx.rs.has_method("serve_missiles") or not is_instance_valid(post):return
	var unit=scene.remotes.get(slot)
	if not is_instance_valid(unit) or not unit.alive:return
	var near:Array=post._nearest_fcp(unit.pos)
	if near.size()<2 or int(near[0])<0 or float(near[1])>150.:return
	fx.rs.serve_missiles(slot,"fcp:"+str(int(near[0])))

func send_missile_balance(key:String,slot:int,cost:int)->void:
	if solo or not host or not coop.active or not epoch:return
	var b:=PackedByteArray()
	b.resize(20)
	b.encode_u32(0,RACK_BALANCE)
	b.encode_u32(4,epoch)
	rack_seq+=1
	b.encode_u32(8,rack_seq)
	b[12]=77
	b[13]=slot
	b[14]=cost
	b[15]=fx.rs.missile_stock(key)
	b[16]=0 if key=="convoy" else (1 if key.begins_with("box:") else 2)
	if b[16]!=0:b.encode_u16(17,int(key.get_slice(":",1)))
	coop._broadcast(b)

func _read_balance(sender:int,b:PackedByteArray)->void:
	if sender!=1 or host or solo or session==0 or not net.online() or not net.in_sortie():return
	if not coop.active or epoch==0 or epoch!=coop.epoch or b.decode_u32(4)!=epoch:return
	if b.decode_u32(8)<=rack_seq or b[13]>8 or b[14]>2 or b[16]>2 or b[15]>[2,1,6][b[16]]:return
	if not is_instance_valid(fx.rs) or not fx.rs.has_method("receive_refill"):return
	rack_seq=b.decode_u32(8)
	var key:String=["convoy","box:","fcp:"][b[16]]
	if b[16]!=0:key+=str(b.decode_u16(17))
	fx.rs.missile_units[key]=int(b[15])
	if b[13]==net.my_slot and b[14]>0:
		fx.rs.receive_refill(key,int(b[14]))
		_last_fee=-1

# Only the missing rack's cost travels upstream. Host completion of native
# service is required for any grant. No client chooses a slot or a depot.
func _send_fee(dt:float)->void:
	if not is_instance_valid(fx.rs) or not fx.rs.has_method("_priced_rack"):return
	var cost:int=fx.rs._fee(fx.rs._priced_rack())
	_fee_refresh-=dt
	if cost==_last_fee and _fee_refresh>0.:return
	var b:=PackedByteArray()
	b.resize(14)
	b.encode_u32(0,RACK_NEED)
	b.encode_u32(4,epoch)
	b[12]=77
	b[13]=cost
	if coop._send(1,b):
		_last_fee=cost
		_fee_refresh=2.

func _receive(sender:int,b:PackedByteArray)->void:
	if b.size()==20 and b.decode_u32(0)==RACK_BALANCE:
		_read_balance(sender,b)
		return
	if host and not solo and session!=0 and b.size()==14 and b.decode_u32(0)==RACK_NEED:
		if not net.online() or not net.is_host() or not net.in_sortie() or not coop.active:return
		if epoch==0 or b.decode_u32(4)!=epoch or b[13]>2 or sender==1:return
		var slot:int=net.slot_of_peer(sender)
		if slot<=0 or coop.members.get(slot)!=sender or not is_instance_valid(fx.rs):return
		if fx.rs.get("rack_fees") is Dictionary:fx.rs.rack_fees[slot]=int(b[13])
		return
	if sender!=1 or host or solo or session==0 or b.size()<BASE or b.decode_u32(0)!=TAG:return
	if not net.online() or net.is_host() or not net.in_sortie() or not coop.active or not coop.members.values().has(1):return
	var era:=b.decode_u32(4)
	var seq:=b.decode_u32(8)
	if era==0 or era!=coop.epoch or (era==epoch and seq<=sequence) or b[14]>LIMIT or b.size()!=BASE+ROW*b[14]:return
	var now:=b.decode_double(24)
	var next:=b.decode_double(32)
	if not is_finite(now) or not is_finite(next) or now<0. or next<now-EPS or b.decode_s64(16)<0:return
	var until:=[]
	for i in 5:
		var u:=b.decode_double(40+8*i)
		if not is_finite(u):return
		until.append(u)
	var incoming:Dictionary={}
	for i in b[14]:
		var j:=BASE+i*ROW
		var k:=b.decode_u32(j)
		var kind:=int(b[j+4])
		var due:=b.decode_double(j+8)
		var at:=Vector3(b.decode_float(j+16),b.decode_float(j+20),b.decode_float(j+24))
		if kind not in [BARRAGE,AL,DROP,DEFEND] or not is_finite(due) or not at.is_finite() or incoming.has(k):return
		incoming[k]={"kind":kind,"at":at,"due":due,"done":kind==DEFEND or zones.get(k,{}).get("done",k<=received)}
	epoch=era
	sequence=seq
	points=b.decode_s64(16)
	clock=now
	recharge=next
	formation_tier=int(b[15])-1 if b[15]<=4 else -1
	deadlines=until
	used=bool(b[13])
	synced=true
	for k in incoming:
		if k<=received:continue
		var z:Dictionary=incoming[k]
		if z.kind<3:
			fx.prepare(z.kind,z.at,maxf(0.,clock-z.due+ETA[z.kind]))
			if clock+EPS>=z.due:
				z.done=true
				fx.execute(z.kind,z.at,maxf(0.,clock-z.due))
	for k in incoming:received=maxi(received,k)
	zones=incoming

# F-47 Formation. Only the simulation authority updates the local flight's live AI.
# Keep the original pilot class, XP and roster data intact. Rebuild from a pre-link
# snapshot, never from the previous application, even when multiple F-47s fly.
const F47_RANKS=preload("res://scripts/pilot_ranks.gd")
const F47_NEXT:={"ROOKIE":"PILOT","PILOT":"VETERAN","VETERAN":"ACE","ACE":"KENSEI","KENSEI":"MAX"}
const F47_BLADE:={"PILOT":0.12,"VETERAN":0.30,"ACE":0.45}
const F47_LOW:=["react","wobble","spread","lead_err","fire_cone","poor_pick","drift","order_lag","hesitate","freeze","chaff_at","shake","blind","read","timing","whiff","space","tell","recover","panic","pass_err","draw"]
# Per-pilot limits. Preserve the pilot's range, readiness to draw and side-to-side style.
const F47_MAX_SKILL:={"react":0.0,"aim_turn":20.0,"wobble":0.0,"spread":0.0,"lead_err":0.0,"fire_cone":0.0,"poor_pick":0.0,"steer":20.0,"damp":20.0,"drift":0.0,"fight_accel":20.0,"order_lag":0.0,"hesitate":0.0,"freeze":0.0,"dash":1.0,"qd_chain":20.0,"qd_combat":20.0,"jink":20.0,"chaff_at":0.0,"flank":1.0,"shake":0.0,"guard":20.0,"hd":1.0,"reverse":1.0,"blind":0.0}
const F47_MAX_MELEE:={"read":0.0,"read_p":1.0,"parry":1.0,"timing":0.0,"whiff":0.0,"space":0.0,"tell":0.0,"vary":1.0,"tempo":[0.1,0.1],"recover":0.8,"panic":0.0,"counter":1.0,"tactics":1.0,"pass_err":0.0,"lunge":1.0,"feint":1.0,"draw":0.0}
const F47_RATE:=[1.0,1.333,1.666,2.0]
const F47_RATE_TEXT:=["0%","33.3%","66.6%","100%"]
var formation_tier:=-1
var _formation_next:=0.
var _boosted:Dictionary={}
var _grade_cache:Dictionary={}

func _formation_profile(grade:String)->Dictionary:
	if grade=="MAX":return {"skill":F47_MAX_SKILL.duplicate(true),"melee":F47_MAX_MELEE.duplicate(true)}
	if not _grade_cache.has(grade):
		# The rank data is sparse. Fill all 26 defaults with the native skill setter.
		var unit=preload("res://scripts/wingman_core.gd").new()
		unit.pilot_class=grade
		unit.set_skill(F47_RANKS.skill(grade))
		_grade_cache[grade]={"skill":unit.sk.duplicate(true),"melee":F47_RANKS.melee(grade,"",{}).duplicate(true)}
		unit.free()
	return _grade_cache[grade].duplicate(true)

func _keep_specialty(target:Dictionary,personal:Dictionary)->void:
	for key in personal:
		if key=="fidget" or not target.has(key):target[key]=personal[key]
		elif key=="tempo":
			target[key]=[minf(personal[key][0],target[key][0]),minf(personal[key][1],target[key][1])]
		elif key in F47_LOW:target[key]=minf(target[key],personal[key])
		else:target[key]=maxf(target[key],personal[key])

func _formation_snapshot(w)->Dictionary:
	return {"skill":w.sk.duplicate(true),"own":w.own_skill.duplicate(true),"melee":w.own_melee.duplicate(true),"grade":w.pilot_class,"range":w.style_range,"blade":w.style_blade,"slot":w.slot}

func _set_flight_profile(w,stats:Dictionary,own:Dictionary,blade:Dictionary,dist:String,want:float)->void:
	var style:={}
	if dist!="":style["range"]=dist
	if want>=0.:style["blade"]=want
	w.set_own({"skill":own.duplicate(true),"melee":blade.duplicate(true),"style":style})
	w.set_skill(stats.duplicate(true))

func _promote_wingmate(w)->void:
	var original:=_formation_snapshot(w)
	var grade:String=F47_NEXT[original.grade]
	var profile:=_formation_profile(grade)
	var want:float=original.blade
	if grade=="MAX":
		profile.skill.fidget=original.skill.fidget
	else:
		_keep_specialty(profile.skill,original.own)
		# A hidden AI uses the ACE blade profile. Retain its actual rolled ACE style.
		if original.grade=="ACE":profile.melee=original.melee.duplicate(true)
		else:_keep_specialty(profile.melee,original.melee)
		if want<0. and F47_BLADE.has(grade):want=F47_BLADE[grade]
	_set_flight_profile(w,profile.skill,profile.skill,profile.melee,original.range,want)
	_boosted[w.get_instance_id()]={"ref":weakref(w),"base":original,"applied":_formation_snapshot(w)}
	print("Formation | AI ",w.slot," ",original.grade," -> ",grade)

func _restore_flight(id:int)->void:
	var entry:Dictionary=_boosted[id]
	_boosted.erase(id)
	var w=entry.ref.get_ref()
	if not is_instance_valid(w) or w.is_queued_for_deletion():return
	var base:Dictionary=entry.base
	# A replacement occupant may already own this slot or this reused instance.
	if w.slot!=base.slot or w.pilot_class!=base.grade:return
	if w.own_skill!=entry.applied.own or w.own_melee!=entry.applied.melee:return
	_set_flight_profile(w,base.skill,base.own,base.melee,base.range,base.blade)

func _formation_stop()->void:
	if host and formation_tier>0:_formation_rate(-1)
	for id in _boosted.keys():_restore_flight(id)
	_grade_cache.clear()
	_formation_next=0.
	formation_tier=-1

func _formation_eligible(w)->bool:
	if not is_instance_valid(w) or w==scene.player or not w.is_inside_tree() or not scene.is_ancestor_of(w):return false
	if not w.has_method("set_own") or not w.has_method("set_skill") or w.get("hostile")==true:return false
	if not w.alive or w.get("phase")!="mech" or w.get("_mech_dead")==true:return false
	if w.slot<1 or w.slot>8 or w.slot==scene.player.slot or scene.remotes.has(w.slot) or not F47_NEXT.has(w.pilot_class):return false
	if not solo and (net.sortie_group.has(w.slot) or net.is_human(w.slot)):return false
	return w.sk is Dictionary and w.sk.has("react")

func _formation_airborne(actor)->bool:
	return is_instance_valid(actor) and actor.get("alive")==true and actor.get("hostile")!=true and actor.get("phase") not in ["foot","scooter","pod"] and actor.get("_mech_dead")!=true and actor.get("ejected")!=true

func _formation_source()->int:
	var player=scene.get("player")
	if not is_instance_valid(player) or xp._xb_launched_watching(scene):return -1
	var model=scene.get("player_model")
	var active:bool=xp.account.formation_fitted() and _formation_airborne(player) and is_instance_valid(model) and model.style_id()=="f47"
	if solo:return 0 if active else -1
	if not net.is_host() or not net.in_sortie():return -1
	if not coop.active or coop.epoch!=epoch:return 0 if active else -1
	if not coop.members.has(player.slot):return -1
	var humans:=1
	for s in coop.members:
		if s==player.slot or not net.sortie_group.has(s):continue
		if net.roster.get(s,{}).get("peer",0)!=coop.members[s]:continue
		var peer=scene.remotes.get(s)
		if not is_instance_valid(peer) or peer.get("hostile")==true:continue
		humans+=1
		if active or not coop.f47_peers.get(s,false) or not _formation_airborne(peer):continue
		var body=peer.get("model")
		if not is_instance_valid(body):body=peer.get("mech")
		if is_instance_valid(body) and body.has_method("style_id") and body.style_id()=="f47":active=true
	return clampi(humans-1,0,3) if active else -1

func _formation_period()->float:
	return PERIOD/float(F47_RATE[maxi(0,formation_tier)])

func _formation_rate(tier:int)->void:
	if tier==formation_tier:return
	# Keep the earned fraction, not the old number of seconds.
	var remaining:=maxf(0.,recharge-clock)/_formation_period()
	formation_tier=tier
	recharge=clock+remaining*_formation_period()
	pulse=0.

func _formation_poll(dt:float)->void:
	_formation_next-=dt
	if _formation_next>0.:return
	_formation_next=.10
	_formation_rate(_formation_source())
	var present:={}
	if formation_tier>=0:
		for w in xp.game.wing:
			if not _formation_eligible(w):continue
			var id:int=w.get_instance_id()
			present[id]=true
			if _boosted.has(id):
				var active:Dictionary=_boosted[id].applied
				if w.pilot_class==active.grade and w.slot==active.slot and w.own_skill==active.own and w.own_melee==active.melee:
					if w.sk!=active.skill:w.set_skill(active.skill.duplicate(true))
					continue
				_restore_flight(id)
			_promote_wingmate(w)
	for id in _boosted.keys():
		if not present.has(id):_restore_flight(id)
