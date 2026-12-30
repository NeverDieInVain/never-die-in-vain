extends RefCounted
const InnerSlots = preload("res://scripts/xinba/research/InnerSlots.gd")
## Extra guns have no native seat in NDIV's four-entry snapshot. Only the
## host creates a damaging shot. Ammo, launch and impact effects use the
## existing Coop stream. Reserve a separate sequence range for canisters.
const ASK:=30
const VIEW:=31
const FIRST:=0x40000000
var serial:=FIRST
var queue:Array=[]
var seen:Dictionary={}
var limits:Dictionary={}
var verbose:bool="--qg-log" in OS.get_cmdline_user_args()

func reset()->void:
	serial=FIRST
	queue.clear()
	seen.clear()
	limits.clear()

func shoot(c,i:int,id:String,p:Vector3,v:Vector3,slug:bool)->bool:
	var slot:int=c.net.my_slot
	var pair:Array=c.inner_racks.get(slot,[])
	if not c.active or pair.size()!=2 or i not in [0,1] or pair[i]!=id or id not in InnerSlots.GUNS:return false
	var kind:int={"HE":c.HE,"CAN":c.CAN}.get(c.ammo.mode,c.AP) if slug else 0
	serial+=1
	var xp=c.host.get_parent()
	var flags:int=xp.fit.code(xp.account,id)
	if c.net.is_host():return _accept(c,slot,serial,kind,i,p,v,flags)
	if not c._send(1,c._packet(ASK,slot,serial,kind,i|(flags<<1),p,v)):return false
	_tracer(c,slot,kind,p,v)
	if verbose:print("QNET ask ",slot," ",serial," kind=",kind," side=",i)
	return true

func receive(c,sender:int,b:PackedByteArray)->void:
	# The enclosing _receive has already checked epoch, sender and roster.
	var slot:int=b[13]
	var kind:int=b[14]
	var flags:int=b[15]>>1 if b[12]==ASK else 0
	var i:int=b[15]&1 if b[12]==ASK else b[15]
	var seq:=b.decode_u32(8)
	if seq<=FIRST or seq>0x7fffffff or i>1 or kind not in [0,c.AP,c.HE,c.CAN]:return
	if c.net.is_host():
		if b[12]!=ASK or c.members[slot]!=sender or c.net.slot_of_peer(sender)!=slot:return
	elif b[12]!=VIEW or sender!=1 or slot==c.net.my_slot:return
	if queue.size()>=128:return
	var p:=Vector3(b.decode_float(16),b.decode_float(20),b.decode_float(24))
	var v:=Vector3(b.decode_float(28),b.decode_float(32),b.decode_float(36))
	if not p.is_finite() or not v.is_finite() or v.length()<350. or v.length()>2150.:return
	queue.append([slot,seq,kind,i,p,v,flags])

func advance(c)->void:
	for m in queue:
		var slot:int=m[0]
		var seq:int=m[1]
		var kind:int=m[2]
		var i:int=m[3]
		if not c.members.has(slot) or not c.inner_racks.has(slot):continue
		if c.net.is_host():
			_accept(c,slot,seq,kind,i,m[4],m[5],m[6])
		else:
			if seq<=int(seen.get(slot*2+i,0)):continue
			seen[slot*2+i]=seq
			_tracer(c,slot,kind,m[4],m[5])
			_feedback(c,slot,i,m[4],m[5],kind!=0)
			if verbose:print("QNET show ",slot," ",seq," kind=",kind," side=",i)
	queue.clear()

func _consume(key:int,now:float,rate:float,slug:bool)->bool:
	# A reliable channel may deliver several 36 mm rounds in one tick.
	var cap:=1. if slug else 6.
	var state:Vector2=limits.get(key,Vector2(now,cap))
	var credit:=minf(cap,state.y+maxf(0.,now-state.x)*rate*(1.32 if slug else 1.08))
	if credit<.9999:return false
	limits[key]=Vector2(now,credit-1.)
	return true

func _accept(c,slot:int,seq:int,kind:int,i:int,p:Vector3,v:Vector3,flags:=0)->bool:
	if not c.active or not c.inner_ready or not c.net.is_host() or not c.host.hit.network_host:return false
	if seq<=int(seen.get(slot*2+i,0)) or not c._near_pilot(slot,p):return false
	# A loadout packet alone cannot grant extra guns to another TSF.
	var model=c.host.sc.player_model
	if slot!=c.net.my_slot:
		var remote=c.host.sc.remotes.get(slot)
		if not is_instance_valid(remote):return false
		model=remote.get("model")
		if not is_instance_valid(model):model=remote.get("mech")
	if not is_instance_valid(model) or not model.has_method("style_id") or model.style_id()!="t94p3":return false
	var pair:Array=c.inner_racks.get(slot,[])
	var xp=c.host.get_parent()
	if pair.size()!=2 or pair[i] not in InnerSlots.GUNS or not xp.account.fits_pylon(pair[i]):return false
	var covers:Array=c.covers.get(slot,[])
	if covers.size()==2 and covers[i]:return false
	var w=c.host.guns
	if not is_instance_valid(w):return false
	var stats:Dictionary=xp.fit.remote_stats(xp.account,model.style_id(),pair[i],flags)
	if stats.is_empty():return false
	var slug:=kind!=0
	var speed:float=1100.*(1.+stats.xb_bonus) if slug else float(stats.get("speed",1100.))
	if not p.is_finite() or not v.is_finite() or absf(v.length()-speed)>640.:return false
	var rate:float=.8*stats.xb_rate if slug else float(stats.get("rate",18.))
	if not _consume(slot*4+i*2+int(slug),c.ticks,rate,slug):return false
	seen[slot*2+i]=seq
	if not slug or (kind==c.AP and slot==c.net.my_slot):
		var n:int=w._tracers.size()
		var dmg:float=c.ammo.AP_DAMAGE*stats.xb_damage if slug else float(stats.get("dmg",1.5))
		var pen:float=c.ammo.AP_PEN if slug else float(stats.get("pen",0.))
		w._spawn(p,v,dmg,0.,2.4 if slug else 1.,true,slot,Color.TRANSPARENT,2.2,pen,slug)
		if w._tracers.size()<=n:return false
		if slug:
			c.ammo.arm_ap(c.host,w._tracers.back(),stats.xb_damage)
			w._tracers.back().xb_soil=c._ap_ground.bind(slot,seq,4+i,c.epoch)
	if slug:
		c.host.prepare_fx()
		c._resolve(slot,seq,kind,4+i,p,v,stats)
	c._broadcast(c._packet(VIEW,slot,seq,kind,i,p,v))
	if slot!=c.net.my_slot:_feedback(c,slot,i,p,v,slug)
	if verbose:print("QNET host ",slot," ",seq," kind=",kind," side=",i)
	return true

func _tracer(c,slot:int,kind:int,p:Vector3,v:Vector3)->void:
	# SHOW and IMPACT own both stages of CAN, including its first tracer.
	if kind==c.CAN or not is_instance_valid(c.host.guns):return
	c.host.guns._spawn(p,v,0.,0.,2.4 if kind!=0 else 1.,false,slot,Color.TRANSPARENT,2.2,0.,kind!=0)

func _feedback(c,slot:int,i:int,p:Vector3,v:Vector3,slug:bool)->void:
	var xp=c.host.get_parent()
	if xp.quad.has_method("remote_kick"):xp.quad.remote_kick(slot,i,slug)
	var w=c.host.guns
	if not is_instance_valid(w):return
	w.xb_inner_flash(p,v.normalized(),slug,Vector3.ZERO,true,slot)
	if is_instance_valid(w.sfx) and is_instance_valid(c.host.sc.player):
		w.sfx.play("slug120b" if slug else "rifle",-7.,.04,p.distance_to(c.host.sc.player.pos))
