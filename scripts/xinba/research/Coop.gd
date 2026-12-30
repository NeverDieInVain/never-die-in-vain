extends RefCounted
## Cooperative weapons for the stock 01–08 sortie seats. Keep NDIV's own Net
## node, roster, transports, lobby, shot audio, snapshots and result rows.
## Position data here is in simulation coordinates, never camera space.
const TAG := 0x36574358 # XCW6. 3.6.0 adds weapon and upgrade identifiers to fire requests.
const HELLO := 1
const READY := 2
const J20_POSE:=36
const J20_EDGE:=37
const J20_CONTACT:=38
var j20_peers:Dictionary={}
var j20_enabled:=false
const START := 3
const REQUEST := 4
const AIM := 5
const SHOW := 6
const IMPACT := 7
const TRACK := 8
const STOP := 9
const RACKS := 10
const TALLY := 11
const RACK_IDS := ["","type87v3","amws21","type82","a97","j11ac","j36ac","gws9","gau8","yf23ac","phenix","aim54cpp","pod16","mltms18","r376m","bmpt54","r77","a97m2b","amws120"]
const COVERS:=13

# A request carries a shoulder and the shooter's current view. The host chooses a
# target, consumes a tube and simulates its flight. Views share launch and end.
const POD_ASK:=14
const POD_SHOW:=15
const POD_END:=16
const POD_TRACK:=17
const POD_MISS:=18
const CENTER_BOOST:=19
const POD_SPLIT:=20
const CAWS_RAY:=32
var slug_prev:Dictionary={}
var slug_when:Dictionary={}
var center:Dictionary={}
const POD_TUBES:={"phenix":3,"aim54cpp":4,"pod16":16,"mltms18":18,"r376m":6,"bmpt54":2,"r77":6}
var inner_shots=preload("res://scripts/xinba/research/QuadShots.gd").new()
var pod_serial:=0
var pod_last:Dictionary={}
var pod_seen:Dictionary={}
var pod_fired:Dictionary={}
var pod_queue:Array=[]
var pod_tracks:Dictionary={}

func _pod_capacity(slot:int,side:int)->int:
	if side<0 or side>1 or not members.has(slot) or not racks.has(slot):return 0
	return POD_TUBES.get(pod_id(slot,side),0)

func ask_missile(side:int,view:Dictionary)->void:
	if not active or _pod_capacity(net.my_slot,side)==0:return
	if net.is_host():
		if _alive(net.my_slot):host.get_parent().rack_ui.pods.missiles.request(net.my_slot,side,view)
		return
	pod_serial+=1
	_send(1,_packet(POD_ASK,net.my_slot,pod_serial,side,clampi(roundi(view.degrees*10.),5,100),view.eye,view.axis))

func no_lock(slot:int,side:int)->void:
	if active and net.is_host() and members.has(slot):_send(members[slot],_packet(POD_MISS,slot,0,side))

func emit_missile(slot:int,side:int,index:int,origin:Vector3,forward:Vector3,aim:Vector3)->void:
	if not active or not net.is_host() or index<0 or index>=_pod_capacity(slot,side):return
	if not origin.is_finite() or not forward.is_finite() or not aim.is_finite():return
	var key:=Vector3i(slot,side,index)
	if pod_fired.has(key):return
	pod_fired[key]=true
	pod_tracks[key]={"at":ticks,"aim":aim,"seq":0}
	var b:=_packet(POD_SHOW,slot,0,side,index,origin,forward)
	b.resize(52)
	for i in 3:b.encode_float(40+4*i,aim[i])
	_broadcast(b)
	if verbose:print("COOP missile launch ",key," ",origin," ",aim)

# Transport is unreliable for moving aim points. Retain the most recent sample per tube.
func track_missile(slot:int,side:int,index:int,aim:Vector3)->void:
	if not active or not net.is_host() or not aim.is_finite():return
	var key:=Vector3i(slot,side,index)
	if not pod_tracks.has(key):return
	var tr:Dictionary=pod_tracks[key]
	if ticks-float(tr.at)+.000001<.25 or tr.aim.distance_squared_to(aim)<.0001:return
	tr.at=ticks
	tr.aim=aim
	tr.seq+=1
	_broadcast(_packet(POD_TRACK,slot,tr.seq,side,index,aim))
	if verbose:print("COOP missile track ",key," ",tr.seq," ",aim)

func split_missile(key:Vector3i,pos:Vector3,aim:Vector3)->void:
	if not active or not net.is_host() or not pod_fired.get(key,false):return
	pod_tracks.erase(key)
	_broadcast(_packet(POD_SPLIT,key.x,0,key.y,key.z,pos,aim))

func finish_missile(slot:int,side:int,index:int,position:Vector3)->void:
	if not active or not net.is_host() or not position.is_finite():return
	var key:=Vector3i(slot,side,index)
	if not pod_fired.get(key,false):return
	pod_fired[key]=false
	pod_tracks.erase(key)
	_broadcast(_packet(POD_END,slot,0,side,index,position))
	if verbose:print("COOP missile end ",key," ",position)

func _pod_read(sender:int,slot:int,b:PackedByteArray)->void:
	var op:int=b[12]
	var side:int=b[14]
	var index:int=b[15]
	var capacity:=_pod_capacity(slot,side)
	if capacity<=0 or (op!=POD_ASK and index>=capacity):return
	if net.is_host():
		if op!=POD_ASK or index<5 or index>100 or members[slot]!=sender or net.slot_of_peer(sender)!=slot:return
		var eye:=Vector3(b.decode_float(16),b.decode_float(20),b.decode_float(24))
		var axis:=Vector3(b.decode_float(28),b.decode_float(32),b.decode_float(36))
		if not eye.is_finite() or not axis.is_finite() or absf(axis.length_squared()-1.)>.01 or not _near_pilot(slot,eye):return
		var key:=slot*2+side
		var seq:=b.decode_u32(8)
		if seq<=int(pod_seen.get(key,0)) or ticks-float(pod_last.get(key,-1.))<.08:return
		pod_seen[key]=seq
		pod_last[key]=ticks
		pod_queue.append([slot,side,{"eye":eye,"axis":axis.normalized(),"degrees":index*.1}])
		return
	if sender==1 and op==POD_MISS and slot==net.my_slot:
		var ms=host.get_parent().rack_ui.pods.missiles
		ms.last_fail[side]=ms.time+.6
		return
	if sender!=1 or op not in [POD_SHOW,POD_END,POD_TRACK,POD_SPLIT]:return
	var id:=Vector3i(slot,side,index)
	var pos:=Vector3(b.decode_float(16),b.decode_float(20),b.decode_float(24))
	if not pos.is_finite():return
	if op==POD_SHOW:
		if pod_fired.has(id):return
		var dir:=Vector3(b.decode_float(28),b.decode_float(32),b.decode_float(36))
		var aim:=Vector3(b.decode_float(40),b.decode_float(44),b.decode_float(48))
		if not dir.is_finite() or not aim.is_finite():return
		pod_fired[id]=true
		pod_queue.append([slot,side,index,pos,dir,aim])
	elif op==POD_SPLIT:
		if not pod_fired.get(id,false) or pod_id(slot,side)!="phenix":return
		var goal:=Vector3(b.decode_float(28),b.decode_float(32),b.decode_float(36))
		if goal.is_finite():pod_queue.append([id,pos,goal])
	elif op==POD_TRACK:
		if not pod_fired.get(id,false):return
		var sample:=b.decode_u32(8)
		if sample<=int(pod_tracks.get(id,0)):return
		pod_tracks[id]=sample
		pod_queue.append([slot,side,index,pos,sample])
	elif pod_fired.get(id,false):
		pod_tracks.erase(id)
		pod_fired[id]=false
		pod_queue.append([slot,side,index,pos])

func _pod_step()->void:
	if pod_queue.is_empty():return
	var missiles=host.get_parent().rack_ui.pods.missiles
	for event in pod_queue:
		if net.is_host():
			if _alive(event[0]):missiles.request(event[0],event[1],event[2])
		elif event.size()==3:
			missiles.receive_split(event[0],event[1],event[2])
		elif event.size()==6:
			missiles.receive(event[0],event[1],event[2],event[3],event[4],event[5])
		elif event.size()==5:
			missiles.track(event[0],event[1],event[2],event[3])
		else:
			missiles.finish(event[0],event[1],event[2],event[3])
		if verbose:print("COOP missile dispatch ",event)
	pod_queue.clear()

var covers:Dictionary={}
func sync_center(lit:bool)->void:
	if not active or center.get(net.my_slot,false)==lit:return
	var packet:=_packet(CENTER_BOOST,net.my_slot,0,int(lit))
	if net.is_host():_broadcast(packet)
	elif not _send(1,packet):return
	center[net.my_slot]=lit

func sync_covers(values:Array)->void:
	if not active or not racks.has(net.my_slot) or covers.get(net.my_slot,[])==values:return
	var packet:=_packet(COVERS,net.my_slot,0,int(values[0]),int(values[1]))
	if net.is_host():_broadcast(packet)
	elif not _send(1,packet):return
	covers[net.my_slot]=values.duplicate()
var racks:Dictionary={}
func pod_id(slot:int,side:int)->String:
	if side not in [0,1] or not racks.has(slot):return ""
	if inner_racks.get(slot,["bare","bare"])[side]=="phenix" and not POD_TUBES.has(racks[slot][side]):return "phenix"
	return racks[slot][side]

func sync_racks(pair:Array)->void:
	if not active or racks.has(net.my_slot):return
	var a:=RACK_IDS.find(pair[0])
	var b:=RACK_IDS.find(pair[1])
	if a<0 or b<0:return
	var msg:=_packet(RACKS,net.my_slot,0,a,b)
	if net.is_host():_broadcast(msg)
	elif not _send(1,msg):return
	racks[net.my_slot]=pair.duplicate()
func _receive_rack(sender:int,slot:int,b:PackedByteArray)->void:
	if racks.has(slot) or not members.has(slot) or slot==net.my_slot:return
	if net.is_host():
		if members[slot]!=sender or net.slot_of_peer(sender)!=slot:return
	elif sender!=1:return
	if b[14]>=RACK_IDS.size() or b[15]>=RACK_IDS.size():return
	var pair:=[RACK_IDS[b[14]],RACK_IDS[b[15]]]
	if "bmpt54" in pair and pair!=["bmpt54","bmpt54"]:return
	if "r77" in pair and pair!=["r77","r77"]:return
	racks[slot]=pair
	if net.is_host():_broadcast(_packet(RACKS,slot,0,b[14],b[15]))
	if verbose:print("COOP rack ",slot," ",racks[slot])

const MK=preload("res://scripts/xinba/research/Mk57.gd")
const AP := 1
const HE := 2
const LASER := 3
const OTH := 4
const RAIL := 5
const CAN := 6
const MAIN := {"120mm":AP,"1200mm":OTH,"EM-99":RAIL}
const RATE := [0.,2.,2.,6.2,.33,2.,2.]
const RAIL_TIME := 5.0
const MAX_PILOTS := preload("res://scripts/xinba/research/SpecialHit.gd").MAX_PILOTS
const REACH := preload("res://scripts/xinba/research/SpecialHit.gd").RAIL_RANGE
var host
var net
var api:SceneMultiplayer
var ammo
var active:=false
var members:Dictionary={}
var f47_peers:Dictionary={}
var confirmed:Dictionary={}
var epoch:=0
var sent:=0
var hello_at:=0
var seen:Dictionary={}
var last:Dictionary={}
var ordnance:Array=[]
var beams:Dictionary={}
var displays:Dictionary={}
var pending:Array=[]
var local_beam:=0
var aim_wait:=0.0
var ticks:=0.0
var fx_by_slot:Dictionary={}
var verbose:=false

func setup(controller) -> void:
	host=controller
	net=host.net
	ammo=host.get_parent().ammunition
	api=host.multiplayer as SceneMultiplayer
	verbose="--shell-log" in OS.get_cmdline_user_args()
	if api:api.peer_packet.connect(_receive)

func _roster()->Dictionary:
	if not api or not api.has_multiplayer_peer() or not net.online() or not net.in_sortie():return {}
	if net.get_script().resource_path!="res://scripts/net.gd" or net.roster.size()>MAX_PILOTS:return {}
	if net.sortie_group.size()>MAX_PILOTS or not net.sortie_group.has(net.my_slot):return {}
	var result:Dictionary={}
	for s in net.sortie_group:
		if not s is int or s<1 or s>MAX_PILOTS or not net.roster.has(s):return {}
		var id:=int(net.roster[s].get("peer",0))
		if id<1 or result.values().has(id):return {}
		if id!=api.get_unique_id() and not api.get_peers().has(id):return {}
		result[s]=id
	if result.get(net.my_slot,0)!=api.get_unique_id() or not result.values().has(1):return {}
	return result

func reset() -> void:
	if host.get("mk")!=null:host.mk.reset()
	active=false
	host.hit.network_host=false
	members.clear()
	racks.clear()
	inner_reset()
	_arc_reset()
	covers.clear()
	center.clear()
	pod_serial=0
	inner_shots.reset()
	pod_last.clear()
	pod_seen.clear()
	slug_prev.clear()
	slug_when.clear()
	pod_fired.clear()
	pod_tracks.clear()
	pod_queue.clear()
	host.get_parent().tally.sent.clear()
	host.get_parent().attack_bonus.peer_speed.clear()
	confirmed.clear()
	f47_peers.clear()
	j20_peers.clear()
	j20_enabled=false
	last.clear()
	seen.clear()
	ordnance.clear()
	ammo.clear_canisters()
	beams.clear()
	pending.clear()
	for slot in displays.keys():_end_view(slot)
	for f in fx_by_slot.values():
		if is_instance_valid(f):f.queue_free()
	fx_by_slot.clear()
	epoch=0
	sent=0
	local_beam=0
	aim_wait=0.0
	hello_at=0
	ticks=0.0

func poll()->bool:
	var group:=_roster()
	if group!=members:
		reset()
		host._rail_clear()
		host.rail_stock.clear()
		members=group
		if net.is_host() and not members.is_empty():
			epoch=randi_range(1,2147483647)
			confirmed[net.my_slot]=true
	if members.is_empty():return false
	if not active and net.is_host():
		if confirmed.size()==members.size():
			active=true
			host.hit.network_host=true
			j20_enabled=true
			var announce:=_packet(START)
			announce[17]=1
			_broadcast(announce)
			if verbose:print("COOP active host ",members.keys())
		elif Time.get_ticks_msec()>=hello_at:
			hello_at=Time.get_ticks_msec()+550
			for slot in members:
				if not confirmed.has(slot):_send(members[slot],_packet(HELLO))
	return active

# Fixed-size messages. No object deserialization, player-supplied damage,
# arbitrary target ids, kill events or assignment of another player's slot.
func _packet(op:int,slot:=0,seq:=0,kind:=0,hand:=0,p:=Vector3.ZERO,v:=Vector3.ZERO)->PackedByteArray:
	var b:=PackedByteArray()
	b.resize(40)
	b.encode_u32(0,TAG)
	b.encode_u32(4,epoch)
	b.encode_u32(8,seq)
	b[12]=op
	b[13]=slot
	b[14]=kind
	b[15]=hand
	for i in 3:
		b.encode_float(16+4*i,p[i])
		b.encode_float(28+4*i,v[i])
	return b

func _send(to:int,b:PackedByteArray)->bool:
	if not api.has_multiplayer_peer() or not api.get_peers().has(to):return false
	var motion:=b[12] in [AIM,TRACK,POD_TRACK,INNER_POSE,ARC_MOVE,J20_POSE]
	return api.send_bytes(b,to,MultiplayerPeer.TRANSFER_MODE_UNRELIABLE if motion else MultiplayerPeer.TRANSFER_MODE_RELIABLE,0)==OK

func _broadcast(b:PackedByteArray)->void:
	for peer in members.values():
		if peer!=1:_send(peer,b)

func _receive(sender:int,b:PackedByteArray)->void:
	if b.size() not in [40,42,52,58] or b.decode_u32(0)!=TAG or members.is_empty():return
	if not is_instance_valid(host.sc) or host.sc!=host.get_tree().current_scene or not net.online():return
	if not members.values().has(sender) or sender==api.get_unique_id():return
	var op:int=b[12]
	if b.size()!=(58 if op in [J20_EDGE,J20_POSE] else (52 if op==POD_SHOW else (42 if op==REQUEST else 40))):return
	var ticket:=b.decode_u32(4)
	if ticket==0:return
	if op==HELLO and sender==1 and not net.is_host() and not active:
		epoch=ticket
		var greeting:=_packet(READY,net.my_slot,0,int(host.get_parent().account.speed_unlocked()),int(host.get_parent().account.formation_fitted()))
		greeting[16]=int(host.get_parent().account.j20_blades_unlocked())
		_send(1,greeting)
		return
	if ticket!=epoch:return
	var slot:int=b[13]
	if op==READY and net.is_host() and members.get(slot,0)==sender:
		if not confirmed.has(slot):
			host.get_parent().attack_bonus.peer_speed[slot]=b[14]==1
			f47_peers[slot]=b[15]==1 and net.slot_of_peer(sender)==slot
			j20_peers[slot]=b[16]==1 and net.slot_of_peer(sender)==slot
		confirmed[slot]=true
		return
	if op==START and sender==1 and not net.is_host():
		j20_enabled=b[17]==1
		active=true
		if verbose:print("COOP active client ",net.my_slot)
		return
	if not active or not members.has(slot):return
	if op==J20_CONTACT:
		if sender==1 and not net.is_host() and j20_enabled and slot==net.my_slot:
			host.get_parent().get_node("J20Net").confirm_contact(b.decode_u32(8),b.decode_u32(16))
		return
	if op in [J20_POSE,J20_EDGE]:
		host.get_parent().get_node("J20Net").receive(sender,slot,b)
		return
	if op in [ARC_FIRE,ARC_MOVE,ARC_PEEL]:
		_arc_read(sender,slot,b)
		return
	if op==CAWS_RAY:
		if not net.is_host() or members[slot]!=sender or net.slot_of_peer(sender)!=slot:return
		var shot:=b.decode_u32(8)
		if shot<=int(slug_prev.get(slot,0)) or ticks-float(slug_when.get(slot,-1.))<.25:return
		var eye:=Vector3(b.decode_float(16),b.decode_float(20),b.decode_float(24))
		var contact:=Vector3(b.decode_float(28),b.decode_float(32),b.decode_float(36))
		if not eye.is_finite() or not contact.is_finite() or not _near_pilot(slot,eye):return
		var remote=host.sc.remotes.get(slot)
		if not is_instance_valid(remote) or eye.distance_squared_to(remote.pos)>25.*25.:return
		var gun=host.sc.find_child("Sidearm",true,false)
		if not is_instance_valid(gun) or not gun.has_method("remote_slug"):return
		slug_prev[slot]=shot
		slug_when[slot]=ticks
		gun.remote_slug(slot,eye,contact)
		return
	if op in [INNER_MOUNT,INNER_POSE,INNER_HELLO]:
		inner_receive(sender,slot,b)
		return
	if op>=21 and op<=25:
		if host is Node and host.get_parent().get("recovery"):host.get_parent().recovery.receive(self,sender,b)
		return
	if op in [30,31]:
		inner_shots.receive(self,sender,b)
		return
	if op==CENTER_BOOST:
		if slot==net.my_slot or b[14]>1:return
		if net.is_host():
			if members[slot]!=sender or net.slot_of_peer(sender)!=slot:return
		elif sender!=1:return
		var lit:=b[14]==1
		if center.get(slot,false)==lit:return
		center[slot]=lit
		if net.is_host():_broadcast(_packet(CENTER_BOOST,slot,0,int(lit)))
		return
	if op in [POD_ASK,POD_SHOW,POD_END,POD_TRACK,POD_MISS,POD_SPLIT]:
		_pod_read(sender,slot,b)
		return
	if op==COVERS:
		if slot==net.my_slot or not racks.has(slot) or b[14]>1 or b[15]>1:return
		if net.is_host():
			if members[slot]!=sender or net.slot_of_peer(sender)!=slot:return
		elif sender!=1:return
		var state:=[b[14]==1,b[15]==1]
		if covers.get(slot,[])==state:return
		covers[slot]=state
		if net.is_host():_broadcast(_packet(COVERS,slot,0,b[14],b[15]))
		return
	if op==RACKS:
		_receive_rack(sender,slot,b)
		return
	if op==TALLY:
		if sender==1 and not net.is_host() and slot==net.my_slot:host.get_parent().tally.receive(slot,b)
		return
	if pending.size()>=120:return
	if net.is_host():
		if op not in [REQUEST,AIM] or members[slot]!=sender or net.slot_of_peer(sender)!=slot:return
	elif sender!=1 or op not in [SHOW,IMPACT,TRACK,STOP]:return
	var seq:=b.decode_u32(8)
	var kind:int=b[14]
	var hand:int=b[15]
	if seq==0 or kind<AP or kind>MK.LAST:return
	if MK.on_wire(kind) and (hand>1 or op not in [REQUEST,SHOW,IMPACT]):return
	if hand>3 and not (hand in [4,5] and not net.is_host() and sender==1 and op in [SHOW,IMPACT] and kind in [AP,HE,CAN]):return
	var p:=Vector3(b.decode_float(16),b.decode_float(20),b.decode_float(24))
	var v:=Vector3(b.decode_float(28),b.decode_float(32),b.decode_float(36))
	if not p.is_finite() or not v.is_finite():return
	var modifiers:Dictionary={}
	if op==REQUEST:
		modifiers=_remote_fit(slot,hand,kind,b[40],b[41])
		if modifiers.is_empty():return
	pending.append([op,slot,seq,kind,hand,p,v,modifiers])

# A pose update only drives the two shoulder pivots on a remote
# Workshop A-10. Keep ammo, hit reporting and tracers in native NDIV.
func _remote_fit(slot:int,hand:int,kind:int,gun:int,flags:int)->Dictionary:
	var xp=host.get_parent()
	if gun<=0 or gun>=xp.fit.IDS.size():return {}
	var id:String=xp.fit.IDS[gun]
	var other=host.sc.remotes.get(slot)
	if not is_instance_valid(other):return {}
	var m=other.get("model")
	if not is_instance_valid(m):m=other.get("mech")
	if not is_instance_valid(m) or not m.has_method("style_id"):return {}
	var frame:String=xp.attack_bonus.remote_style(net,slot,m)
	if id=="p100_fixed" or frame=="su30t4":
		if frame!="su30t4" or id!="p100_fixed" or flags!=0 or hand not in [0,1] or kind not in [AP,HE,CAN]:return {}
		return {"xb_damage":1.,"xb_rate":1.,"xb_bonus":0.,"speed":1100.}
	if MK.on_wire(kind):
		if id!="mk57" or hand not in [0,1] or flags!=kind-MK.REGISTER:return {}
		return xp.fit.remote_stats(xp.account,frame,id,flags)
	if id=="mk57":return {}
	if hand>=2:
		var mounts:Array=racks.get(slot,[])
		if mounts.size()!=2 or mounts[hand-2]!=id or not xp.account.fits_pylon(id):return {}
	if kind in [AP,HE,CAN]:
		if not xp.account.gun_defs[id].dual and id not in ["jf120","amws120"]:return {}
	elif id!={LASER:"j36l",OTH:"oth1200",RAIL:"rail99"}.get(kind,""):return {}
	return xp.fit.remote_stats(xp.account,frame,id,flags)

func _alive(slot:int)->bool:
	if slot==net.my_slot:return is_instance_valid(host.sc.player) and host.sc.player.alive
	var r=host.sc.remotes.get(slot)
	return is_instance_valid(r) and r.alive

func _near_pilot(slot:int,p:Vector3)->bool:
	if not _alive(slot):return false
	if slot==net.my_slot:return true
	var r=host.sc.remotes[slot]
	# The replicated mech can trail a boosting shooter by several frames.
	var gap:=clampf(135.0+float(net.rtt_s(members[slot]))*550.,135.,450.)
	return p.distance_squared_to(r.pos)<gap*gap

func _accept(slot:int,seq:int,kind:int,hand:int,p:Vector3,v:Vector3)->bool:
	if seq<=int(seen.get(slot,0)) or not _near_pilot(slot,p):return false
	if hand>=2 and kind not in [AP,HE,CAN]:return false
	if not v.is_finite() or not p.is_finite() or v.length()<0.001:return false
	var k:=slot*4+hand
	var min_gap:float
	if MK.on_wire(kind):
		if hand>1 or absf(v.length()-MK.VELOCITY)>2.:return false
		k=slot*4 # one and only one two-handed channel
		min_gap=.80*60./MK.RPM
	else:min_gap=0.62/RATE[kind] if kind!=RAIL else RAIL_TIME+host.RAIL_CHARGE
	# FARP can replace the gun on the same hand between two shots.
	# Never let a previous shell start the newly mounted heavy gun's timer.
	var group:=AP if kind in [AP,HE,CAN] else (MK.REGISTER if MK.on_wire(kind) else kind)
	k=k*8+group
	if ticks-float(last.get(k,-90.0))<min_gap:return false
	if kind==RAIL and beams.has(slot):return false
	seen[slot]=seq
	last[k]=ticks
	return true

func fire()->void:
	if not active or host.sc!=host.get_tree().current_scene:return
	var w=host.guns
	var idx:=int(w.last_gun)
	var bank=w.guns.get(w.last_slot,[])
	if w.last_slot not in ["arms","pintles"] or idx<0 or idx>1 or idx>=bank.size() or w._tracers.is_empty():return
	var t:Dictionary=w._tracers.back()
	var g:Dictionary=ammo.fired_barrel(bank[idx],t)
	if not t.get("mine",false) or t.get("by",-1)!=net.my_slot or t.get("age",-1)!=0 or t.get("life",0)<=0 or t.get("dmg",0)<=0:return
	var slug:bool=g.get("slug",false) and t.get("slug",false) and is_equal_approx(float(t.cal),2.4)
	var kind:int=AP if slug else int(MAIN.get(str(g.get("calibre","")).replace(" ",""),0))
	if kind==0:return
	if kind==AP and ammo.mode=="HE":kind=HE
	if kind==AP and ammo.mode=="CAN":kind=CAN
	# In a negotiated game even a rejected heavy shot is not a live
	# rifle bullet. The accepted request alone produces the damaging round.
	if kind in [OTH,RAIL]:
		t.life=0.
		t.dmg=0.
		t.pen=0.
		t.splash=0.
	var hand:=idx+(2 if w.last_slot=="pintles" else 0)
	var p:Vector3=t.start
	var v:Vector3=t.vel
	if v.is_zero_approx() or not v.is_finite() or not p.is_finite():return
	if kind in [AP,HE,CAN]:
		if not slug:v=v.normalized()*ammo.SPEED
	elif kind==RAIL:
		var pose:Dictionary=host._rail_pose(idx)
		if not pose.is_empty():
			p=pose.p
			v=pose.d
	sent+=1
	if net.is_host():
		if not _accept(net.my_slot,sent,kind,hand,p,v):return
	else:
		var packet:=_packet(REQUEST,net.my_slot,sent,kind,hand,p,v)
		var xp=host.get_parent()
		var id:String=g.get("gs",{}).get("xb_id","")
		if id=="xb_p100" and g.get("xb_t4",false):id="p100_fixed"
		var serial:int=xp.fit.IDS.find(id)
		if serial<=0:return
		packet.append(serial)
		packet.append(xp.fit.code(xp.account,id))
		if not _send(1,packet):return
	var modifiers:Dictionary=g.get("gs",{})
	var gain:=float(modifiers.get("xb_damage",1.))
	# Stock remote_shot is a cosmetic tracer. Retain the normal shot sound
	# and shot counter. Only the server may retain a live projectile.
	if kind==AP and net.is_host():
		if not slug:ammo.native_ap(t)
		ammo.arm_ap(host,t,gain)
		ammo.needle(host,t)
		t.xb_soil=_ap_ground.bind(net.my_slot,sent,hand,epoch)
	else:
		if kind==AP:ammo.remote_ap(host,net.my_slot,sent,p,v)
		t.life=0.0
		t.dmg=0.0
		t.pen=0.0
		t.splash=0.0
	host.prepare_fx()
	if kind==RAIL:
		local_beam=sent
		aim_wait=0.
		host._rail_begin(idx,p,v.normalized(),host.RAIL_DAMAGE*gain)
	if net.is_host():_resolve(net.my_slot,sent,kind,hand,p,v,modifiers)
	if verbose:print("COOP fire ",net.my_slot," ",sent," type=",kind," hand=",hand," pos=",p," vel=",v)

func _resolve(slot:int,seq:int,kind:int,hand:int,p:Vector3,v:Vector3,modifiers:Dictionary={})->void:
	var gain:=float(modifiers.get("xb_damage",1.))
	var bonus:=float(modifiers.get("xb_bonus",0.))
	if not active or not net.is_host() or not host.hit.network_host:return
	var dir:=v.normalized()
	if MK.on_wire(kind):
		host.mk.launch(host,slot,seq,kind-MK.REGISTER,hand,p,v,true,gain)
		_broadcast(_packet(SHOW,slot,seq,kind,hand,p,v))
		if verbose:print("COOP MK57 resolve ",slot,"/",seq," code=",kind-MK.REGISTER)
		return
	var tip:=p+dir*REACH
	var hits:Array=[]
	match kind:
		CAN:
			ammo.canister(host,p,dir,slot,true,seq,hand,gain,bonus)
			tip=dir
		AP:
			# SHOW's endpoint conveys one second of flight for spectators.
			tip=p+dir*clampf(v.length(),500.,1700.)
			if slot!=net.my_slot:
				var previous:int=host.guns._tracers.size()
				host.guns._spawn(p,dir*clampf(v.length(),500.,1700.),ammo.AP_DAMAGE*gain,0.,2.4,true,slot,Color.TRANSPARENT,2.2,ammo.AP_PEN,true)
				if host.guns._tracers.size()>previous:
					var slug:Dictionary=host.guns._tracers.back()
					ammo.arm_ap(host,slug,gain)
					ammo.needle(host,slug)
					slug.xb_soil=_ap_ground.bind(slot,seq,hand,epoch)
		HE,OTH:
			var speed:float=1550.0 if kind==OTH else clampf(v.length(),500.,1700.)
			ordnance.append({"p":p,"v":dir*speed,"owner":slot,"seq":seq,"kind":kind,"hand":hand,"left":2.2,"damage":gain*(ammo.HE_DAMAGE if kind==HE else host.OTH_DAMAGE)})
			tip=p+dir*speed*2.2
		LASER:
			var r:Dictionary=host.hit.pierce(host.sc,"j36l",p,dir,10.2*gain,2200.,slot)
			if not r.ok:return
			tip=r.point
			hits=r.hits
		RAIL:
			beams[slot]={"gain":gain,"seq":seq,"p":p,"dir":dir,"age":-host.RAIL_CHARGE,"sample":0,"due":{},"hand":hand,"tx":0.}
	if verbose:print("COOP resolve ",slot," ",seq," type=",kind," hits=",hits.size())
	_view(slot,seq,kind,p,tip,hits)
	_broadcast(_packet(SHOW,slot,seq,kind,hand,p,tip))

func _ap_ground(at:Vector3,v:Vector3,slot:int,seq:int,hand:int,ticket:int)->void:
	if active and epoch==ticket and net.is_host() and members.has(slot):
		_broadcast(_packet(IMPACT,slot,seq,AP,hand,at,v))

func can_open(slot:int,seq:int,hand:int,at:Vector3,d:Vector3)->void:
	if active and net.is_host():
		_broadcast(_packet(IMPACT,slot,seq,CAN,hand,at,d))

func _end_view(slot:int)->void:
	if not displays.has(slot):return
	var voice=displays[slot].voice
	if is_instance_valid(voice):voice.queue_free()
	var f=fx_by_slot.get(slot)
	if is_instance_valid(f):f.rail_stop()
	displays.erase(slot)

func _view(slot:int,seq:int,kind:int,p:Vector3,tip:Vector3,hits:Array)->void:
	if verbose:print("COOP show ",slot," ",seq," type=",kind)
	if kind==AP:
		# The shooter already drew its own round. P3's inner barrels
		# already use the separate QuadShots VIEW channel.
		if net.is_host() or slot==net.my_slot or seq>inner_shots.FIRST:return
		var v:Vector3=tip-p
		if not v.is_finite() or v.length()<499. or v.length()>1701.:return
		ammo.remote_ap(host,slot,seq,p,v)
		return
	if kind==HE:return
	if kind==CAN:
		if not net.is_host():ammo.canister(host,p,tip,slot,false,seq)
		return
	host.prepare_fx()
	if not is_instance_valid(host.effects):return
	if kind!=RAIL:
		host.effects.fire("oth1200" if kind==OTH else "j36l",p,tip,hits)
		return
	if slot==net.my_slot:return
	_end_view(slot)
	var fx=fx_by_slot.get(slot)
	if not is_instance_valid(fx):
		fx=host.fx_script.new()
		host.game.world_root.add_child(fx)
		fx_by_slot[slot]=fx
	displays[slot]={"seq":seq,"at":ticks,"voice":null,"released":false,"p":p,"tip":tip}
	fx.rail_charge(p,(tip-p).normalized(),0.0)
	_rail_cue(displays[slot],"rail99_charge")

func _rail_cue(a:Dictionary,key:String)->void:
	# Keep a single voice per remote shooter. Leave the existing distance law intact.
	if is_instance_valid(a.voice):a.voice.stop()
	if not host.local_reports.has(key) or not is_instance_valid(host.sc) or not is_instance_valid(host.sc.player):return
	if not is_instance_valid(a.voice):
		var player:=AudioStreamPlayer.new()
		player.bus="SFX"
		host.sc.add_child(player)
		a.voice=player
	var voice:AudioStreamPlayer=a.voice
	var near_db:float=host.RAIL_CUE_DB-2.5
	voice.stream=host.local_reports[key].stream
	voice.volume_db=clampf(near_db-20.*log(1.+host.sc.player.pos.distance_to(a.p)/170.)/log(10.),-45.,near_db)
	voice.play()

func _track(slot:int,seq:int,p:Vector3,tip:Vector3,hits:Array)->void:
	if slot==net.my_slot:return
	if not displays.has(slot) or displays[slot].seq!=seq:return
	displays[slot].p=p
	displays[slot].tip=tip
	displays[slot].hits=hits

func _rail_remote(slot:int)->void:
	var a:Dictionary=displays[slot]
	var fx=fx_by_slot.get(slot)
	if not is_instance_valid(fx):return
	var age:float=ticks-a.at-host.RAIL_CHARGE
	var p:Vector3=a.p
	var tip:Vector3=a.tip
	if age<-.000001:
		fx.rail_charge(p,(tip-p).normalized(),maxf(0.,age+host.RAIL_CHARGE))
		return
	if age>=RAIL_TIME-.000001:
		_end_view(slot)
		return
	if not a.released:
		a.released=true
		fx.fire("rail99",p,tip,[])
		_rail_cue(a,"rail99")
	fx.rail_update(p,tip,host.RAIL_RADIUS,maxf(0.0,age),RAIL_TIME,a.get("hits",[]))
	a.erase("hits")

func _burst(kind:int,p:Vector3,v:=Vector3.DOWN*1100.)->void:
	if kind==HE:
		ammo.he_fx(host,p,v)
		return
	host.prepare_fx()
	if is_instance_valid(host.effects):host.effects.explode(p,host.RADIUS)
	host._sound(p)
	if verbose:print("COOP blast ",kind," ",p)

func _shells(dt:float)->void:
	for i in range(ordnance.size()-1,-1,-1):
		var a:Dictionary=ordnance[i]
		var step:=minf(dt,a.left)
		a.left-=step
		if a.kind==HE:a.v.y-=9.8*step
		var dir:Vector3=a.v.normalized()
		var c:Dictionary=host.hit.impact(host.sc,a.p,dir,a.v.length()*step)
		if a.kind==HE or a.kind==OTH:host.hit.trace_heavy(host.sc,a.p,dir,c)
		if not c.ok:
			ordnance.remove_at(i)
			continue
		if a.kind==HE and is_instance_valid(host.effects):
			host.effects._line(a.p,c.point,0.068,Color(1.,.73,.32,.85),.038)
		a.p=c.point
		if not c.did_hit and a.left>.00001:continue
		ordnance.remove_at(i)
		if a.kind==HE:
			if not c.did_hit:continue
			ammo.blast(host,a,c,dir)
		else:
			host.hit.explode(host.sc,a.p,a.damage,host.RADIUS,c.get("direct_fort"),dir,a.owner,c)
		if verbose:print("COOP impact ",a.owner," ",a.seq," type=",a.kind," damage=",a.damage," radius=",ammo.RADIUS if a.kind==HE else host.RADIUS," contact=",c.did_hit)
		_burst(a.kind,a.p,a.v)
		_broadcast(_packet(IMPACT,a.owner,a.seq,a.kind,a.hand,a.p,a.v))

func _beam_step(dt:float)->void:
	for slot in beams.keys():
		var a:Dictionary=beams[slot]
		# Authoritative host uses exactly the local shooter's time when it
		# owns the gun. Other pilots start on acceptance of the request.
		if slot==net.my_slot and not host.rail.is_empty():a.age=host.rail.age
		if a.age>=RAIL_TIME-.000001 or not _alive(slot) or (slot==net.my_slot and host.rail.is_empty()):
			_broadcast(_packet(STOP,slot,a.seq,RAIL,a.hand))
			_end_view(slot)
			if verbose:print("COOP stop ",slot," ",a.seq," duration=",a.age," contacts=",a.due.size()," samples=",a.sample)
			beams.erase(slot)
			continue
		var res:Dictionary={"ok":true,"point":a.p+a.dir*REACH,"hits":[]}
		if a.age>=-.000001:res=host._rail_trace(a,host.RAIL_DAMAGE*a.gain,slot)
		a.age+=dt
		if not res.ok:continue
		a.tx-=dt
		if a.tx<=0.:
			_broadcast(_packet(TRACK,slot,a.seq,RAIL,a.hand,a.p,res.point))
			a.tx=.05
		_track(slot,a.seq,a.p,res.point,res.hits)

func advance(dt:float)->void:
	if not active:return
	ticks+=dt
	inner_shots.advance(self)
	_pod_step()
	_arc_tick(dt)
	var server:bool=net.is_host()
	for msg in pending:
		var op:int=msg[0]
		var slot:int=msg[1]
		var seq:int=msg[2]
		var kind:int=msg[3]
		var hand:int=msg[4]
		var p:Vector3=msg[5]
		var v:Vector3=msg[6]
		if server:
			if op==REQUEST and _accept(slot,seq,kind,hand,p,v):
				_resolve(slot,seq,kind,hand,p,v,msg[7])
			elif op==AIM and kind==RAIL and beams.has(slot) and beams[slot].seq==seq and beams[slot].hand==hand and _near_pilot(slot,p) and v.length()>.95 and v.length()<1.05:
				beams[slot].p=p
				beams[slot].dir=v.normalized()
		else:
			if op==SHOW and MK.on_wire(kind):
				host.mk.launch(host,slot,seq,kind-MK.REGISTER,hand,p,v,false)
			elif op==IMPACT and MK.on_wire(kind):
				host.mk.end_view(host,slot,seq,kind-MK.REGISTER,p,v)
			elif op==SHOW:_view(slot,seq,kind,p,v,[])
			elif op==IMPACT and kind==AP:
				ammo.stop_ap(slot,seq)
				host.guns.xb_ap_dust(p,v,slot)
			elif op==IMPACT and kind==CAN:ammo.remote_open(host,slot,seq,p,v)
			elif op==IMPACT and kind in [HE,OTH]:_burst(kind,p,v)
			elif op==TRACK and kind==RAIL:_track(slot,seq,p,v,[])
			elif op==STOP and displays.has(slot) and displays[slot].seq==seq:_end_view(slot)
	pending.clear()
	if not host.rail.is_empty() and local_beam>0:
		var r:Dictionary=host.rail
		if server and beams.has(net.my_slot):
			beams[net.my_slot].p=r.p
			beams[net.my_slot].dir=r.dir
		elif not server:
			aim_wait-=dt
			if aim_wait<=0.:
				_send(1,_packet(AIM,net.my_slot,local_beam,RAIL,r.idx,r.p,r.dir))
				aim_wait=.05
	if server:
		_shells(dt)
		_beam_step(dt)
	for slot in displays.keys():
		_rail_remote(slot)


# Auxiliary mounts share the active sortie membership.
const INNER_MOUNT:=26
const INNER_POSE:=27
const INNER_HELLO:=28
const InnerSlots = preload("res://scripts/xinba/research/InnerSlots.gd")
var inner_ready:=false
var inner_caps:={}
var inner_racks:={}
var inner_view:={}
var inner_clock:=0.
var inner_last:=[]
var inner_seq:=0

func inner_reset():
	inner_ready=false
	inner_caps.clear()
	inner_racks.clear()
	inner_view.clear()
	inner_clock=0.
	inner_last=[]
	inner_seq=0

func inner_tick()->bool:
	if not active:return false
	if not inner_ready and net.is_host():
		if inner_caps.is_empty():
			inner_caps[net.my_slot]=true
			_broadcast(_packet(INNER_HELLO,net.my_slot,0,0))
		if inner_caps.size()==members.size():
			inner_ready=true
			_broadcast(_packet(INNER_HELLO,net.my_slot,0,2))
			if verbose:print("QUAD ready ",members.keys())
	return inner_ready

func inner_equip(ids:Array):
	if not inner_ready or inner_racks.has(net.my_slot):return
	if not InnerSlots.valid(host.sc.player_model.style_id(),ids):return
	var a:=InnerSlots.encode(ids[0])
	var b:=InnerSlots.encode(ids[1])
	if a<0 or b<0:return
	var msg:=_packet(INNER_MOUNT,net.my_slot,0,a,b)
	if net.is_host():_broadcast(msg)
	elif not _send(1,msg):return
	inner_racks[net.my_slot]=ids.duplicate()

func inner_pose(dt:float,progress:float,held:int,left:Vector3,right:Vector3):
	if not inner_ready or not inner_racks.has(net.my_slot):return
	inner_clock-=dt
	if inner_clock>0.:return
	var fraction:=clampi(roundi(progress*255.),0,255)
	var state:=[fraction,held,left.snapped(Vector3.ONE*.0075),right.snapped(Vector3.ONE*.0075)]
	inner_seq+=1
	inner_clock=.06 if fraction>0 else .16
	if state==inner_last and inner_seq%6!=0:return
	inner_last=state
	var msg:=_packet(INNER_POSE,net.my_slot,inner_seq,fraction,held,left,right)
	if net.is_host():_broadcast(msg)
	else:_send(1,msg)

func inner_receive(sender:int,slot:int,b:PackedByteArray):
	if slot==net.my_slot:return
	if net.is_host():
		if members.get(slot)!=sender or net.slot_of_peer(sender)!=slot:return
	elif sender!=1:return
	if b[12]==INNER_HELLO:
		if net.is_host():
			if b[14]==1:inner_caps[slot]=true
		elif b[14]==0:
			_send(1,_packet(INNER_HELLO,net.my_slot,0,1))
		elif b[14]==2:
			inner_ready=true
		return
	if not inner_ready:return
	if b[12]==INNER_MOUNT:
		if inner_racks.has(slot):return
		var left:=InnerSlots.decode(b[14])
		var right:=InnerSlots.decode(b[15])
		if left.is_empty() or right.is_empty():return
		var pilot=host.sc.remotes.get(slot)
		if is_instance_valid(pilot):
			var model=pilot.get("model")
			if not is_instance_valid(model):model=pilot.get("mech")
			if is_instance_valid(model) and model.has_method("style_id") and not InnerSlots.valid(model.style_id(),[left,right]):return
		if not InnerSlots.valid("f14",[left,right]) and not InnerSlots.valid("t94p3",[left,right]):return
		inner_racks[slot]=[left,right]
		if verbose:print("QUAD receive ",slot," ",inner_racks[slot])
	elif b[12]==INNER_POSE:
		if not inner_racks.has(slot) or b[15]>3:return
		var seq:=b.decode_u32(8)
		if seq<=inner_view.get(slot,{}).get("seq",0):return
		var dirs:=[Vector3.ZERO,Vector3.ZERO]
		for i in 2:
			var v:=Vector3(b.decode_float(16+12*i),b.decode_float(20+12*i),b.decode_float(24+12*i))
			if not v.is_finite() or v.length_squared()>1.01:return
			dirs[i]=v
		inner_view[slot]={"seq":seq,"u":b[14]/255.,"held":b[15],"dirs":dirs}
	else:return
	if net.is_host():_broadcast(b)



# Keep NDIV's native remote smoke and its one zero-damage carrier. These
# messages carry display data only. They never launch or resolve a round.
const ARC_FIRE:=33
const ARC_MOVE:=34
const ARC_PEEL:=35
var arc_fx=preload("res://scripts/xinba/research/Warhead.gd").new()
var arc_views:={}
var arc_seq:=0
var arc_limits:={}

func _arc_reset()->void:
	arc_views.clear()
	arc_limits.clear()
	arc_seq=0
	for a in arc_fx.packs:
		if is_instance_valid(a.view):a.view.queue_free()
	arc_fx.packs.clear()
	if is_instance_valid(arc_fx.ignition):arc_fx.ignition.stop()

func _arc_send(dt:float)->void:
	var rack=host.guns.get("pauldron")
	if not is_instance_valid(rack) or not rack.get("xb_warhead"):return
	for a in rack.xb_warhead.watching:
		var p=a.p
		if not is_instance_valid(p) or not p.mine or p.mid!=a.mid or a.mid<0 or a.mid>63:continue
		if a.get("peel_tx",false):continue
		var mode:=ARC_FIRE
		var origin:Vector3=p.pos
		var vec:Vector3=p.vel
		if a.has("separated"):
			mode=ARC_PEEL
			origin=a.separated.origin
			vec=a.separated.goal
			a.peel_tx=true
		elif a.has("arc_tx"):
			a.arc_tx-=dt
			if a.arc_tx>.000001:continue
			mode=ARC_MOVE
		a.arc_tx=.125
		arc_seq+=1
		var b:=_packet(mode,net.my_slot,arc_seq,a.mid,0,origin,vec)
		if net.is_host():_broadcast(b)
		else:_send(1,b)

func _arc_read(sender:int,slot:int,b:PackedByteArray)->void:
	if slot==net.my_slot or b[14]>63:return
	if net.is_host():
		if members.get(slot)!=sender or net.slot_of_peer(sender)!=slot:return
	elif sender!=1:return
	var op:=int(b[12])
	var p:=Vector3(b.decode_float(16),b.decode_float(20),b.decode_float(24))
	var v:=Vector3(b.decode_float(28),b.decode_float(32),b.decode_float(36))
	if not p.is_finite() or not v.is_finite() or p.length_squared()>1.e10:return
	if op==ARC_PEEL:
		if p.distance_squared_to(v)>4000.*4000.:return
	elif v.length_squared()>5000.*5000.:return
	var key:=(slot<<6)|int(b[14])
	var seq:=b.decode_u32(8)
	var a:Dictionary=arc_views.get(key,{})
	if seq<=int(a.get("seq",0)) or a.get("split",false):return
	if op==ARC_FIRE and not a.is_empty():return
	var rate:Dictionary=arc_limits.get(slot,{"until":0.,"n":0,"shots":0})
	if ticks>=rate.until:
		rate={"until":ticks+1.,"n":0,"shots":0}
		arc_limits[slot]=rate
	if rate.n>=180 or (op!=ARC_MOVE and rate.shots>=24):return
	rate.n+=1
	if op!=ARC_MOVE:rate.shots+=1
	if net.is_host():_broadcast(b)
	a.seq=seq
	a.at=ticks
	a.p=p
	a.v=v
	a.split=op==ARC_PEEL
	if op==ARC_FIRE:a.sound=true
	arc_views[key]=a

func _arc_tick(dt:float)->void:
	if not is_instance_valid(host.guns):return
	_arc_send(dt)
	if arc_views.is_empty() and arc_fx.packs.is_empty():return
	var pj=host.guns.get("_pj")
	var sc=host.sc
	if not is_instance_valid(pj) or not is_instance_valid(sc.get("world_root")):return
	for key in arc_views.keys():
		var a:Dictionary=arc_views[key]
		var age:float=ticks-a.at
		if age>1.6:
			arc_views.erase(key)
			continue
		var p=pj._copies.get(key)
		if not is_instance_valid(p) or p.mine or p.by!=(key>>6) or p.dmg!=0.:continue
		if a.get("sound",false) and is_instance_valid(sc.player):
			a.sound=false
			arc_fx.prepare_sound(host.guns)
			if is_instance_valid(arc_fx.ignition):
				arc_fx.ignition.volume_db=clampf(-5.-20.*log(1.+sc.player.pos.distance_to(a.p)/170.)/log(10.),-45.,-5.)
				arc_fx.ignition.play()
				if arc_fx.log_on:print("XB REMOTE IGNITION ",key," ",arc_fx.ignition.playing)
		if a.split:
			if not a.has("bundle"):
				arc_fx._split(sc,{"pos":a.p,"mid":key},a.v,true)
				a.bundle=arc_fx.packs.back()
			var t:=minf(1.,a.bundle.age/a.bundle.duration)
			p.pos=a.p.lerp(a.v,t)
			p.vel=(a.v-a.p)/a.bundle.duration if t<1. else Vector3.ZERO
		elif age<.3:
			p.pos=a.p+a.v*age
			p.vel=a.v
	for i in range(arc_fx.packs.size()-1,-1,-1):
		if arc_fx._step(sc,pj,arc_fx.packs[i],dt):arc_fx.packs.remove_at(i)

# All balance numbers live on the host. The extra byte identifies one of nine
# legal combinations. No damages, hit results or target identities from clients.
func mk_request(code:int,hand:int,p:Vector3,v:Vector3,gain:=1.)->void:
	if not active or not MK.known(code) or hand not in [0,1]:return
	var kind:int=MK.REGISTER+code
	sent+=1
	if net.is_host():
		if _accept(net.my_slot,sent,kind,hand,p,v):_resolve(net.my_slot,sent,kind,hand,p,v,{"xb_damage":gain})
	else:
		var packet:=_packet(REQUEST,net.my_slot,sent,kind,hand,p,v)
		packet.append(host.get_parent().fit.IDS.find("mk57"))
		packet.append(code)
		_send(1,packet)

func mk_end(a:Dictionary)->void:
	if not active or not net.is_host() or not members.has(a.owner):return
	_broadcast(_packet(IMPACT,a.owner,a.seq,MK.REGISTER+a.code,a.hand,a.p,a.dir))
