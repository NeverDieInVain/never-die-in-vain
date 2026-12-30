extends RefCounted
## Wreck recovery uses NDIV supply-drop timing and movement limits.
const Ammo=preload("res://scripts/xinba/research/RecoveryAmmo.gd")
const Track=preload("res://scripts/xinba/research/RecoveryTrack.gd")
const Markers=preload("res://scripts/xinba/research/RecoveryUI.gd")
const RECOVERY_RADIUS:=20.0
const WRECK_LIFE:=300.
const RETIRED:=0xffffffff
var deadlines:Dictionary={}
var waiting_key:=""
const REPORT:=21
const SYNC:=22
const ASK:=23
const GRANT:=24
const RECEIPT:=25
var track:=Track.new()
var ui:=Markers.new()
var rows:Array=[]
var stock:Dictionary={}
var opened:Dictionary={}
var fuel_recovered:Dictionary={}
var positions:Dictionary={}
var progress:=-1.
var current:=""
var elapsed:=0.
var sid:=0
var english:=false
var local_stock:=Vector2i(-1,-1)
var reported_key:=""
var reports:Dictionary={}
const NO_REPORT:={}
var pending:Dictionary={}
var last_sent:Dictionary={}
var applied:Dictionary={}
var epoch:=0
var request:=0
var awaiting:=0
var next_poll:=0.
var last_pos:=Vector3.INF
var clock:=0.

func reset()->void:
	ui.clear()
	track.reset()
	fuel_recovered.clear()
	for table in [stock,opened,positions,reports,pending,last_sent,applied,deadlines]:table.clear()
	waiting_key=""
	rows=[]
	current=""
	elapsed=0.
	progress=-1.
	sid=0
	epoch=0
	clock=0.
	next_poll=0.
	request=0
	awaiting=0
	local_stock=Vector2i(-1,-1)
	reported_key=""
	last_pos=Vector3.INF

func _inside(p,at:Vector3)->bool:
	var d:Vector3=p.pos-at
	return d.x*d.x+d.z*d.z < RECOVERY_RADIUS*RECOVERY_RADIUS

func _ready_to_take(p)->bool:
	if not p.alive or p.phase!="mech" or p.get("downed")==true or not p.grounded or p.agl>=5.:return false
	var v:Vector3=p.vel
	return v.x*v.x+v.z*v.z<16.

func _give(sc,count:Vector2i,co,key:String)->Vector2i:
	var got:=Ammo.add(sc.weapons,count)
	if got==Vector2i.ZERO:return got
	var msg:PackedStringArray=[]
	if got.x:msg.append("36 mm +%d"%got.x)
	if got.y:msg.append("120 mm %s +%d"%[co.ammo.mode,got.y])
	# Only a successful ammo transfer can spend this pilot's one recovery
	# per hull. The caller supplies the stable source / slot / life key,
	# including for a delayed client grant after "current" has changed.
	if not key.is_empty() and not fuel_recovered.has(key) and is_instance_valid(sc.player_model) and "stealth" in sc.get_node("/root/Xinba/XinbaResearch").attack_bonus.perks_for(sc.player_model.style_id()):
		fuel_recovered[key]=true
		var before:float=sc.player.propellant
		if before<100.:
			sc.player.propellant=minf(100.,before+10.)
			var gained:=snappedf(sc.player.propellant-before,.01)
			if gained>0.:msg.append("%s +%s%%"%["FUEL" if english else "燃料",str(gained)])
	ui.success("    /    ".join(msg))
	return got

# Each wreck has a stable source, seat and life number. Transmit rounds,
# never a gun definition or the donor's selected ammunition type.
func _send(co,op:int,key:String,n:Vector2i,at:Vector3,seq:=0,peer:=0)->bool:
	var parts:=key.split(":")
	var slot:=int(parts[1])
	var pkt:PackedByteArray=co._packet(op,co.net.my_slot,seq,slot,1 if parts[0]=="peer" else 0,at)
	pkt.encode_u32(28,n.x)
	pkt.encode_u32(32,n.y)
	pkt.encode_u16(36,int(parts[2]))
	pkt[38]=1 if opened.has(key) else 0
	if peer:return co._send(peer,pkt)
	co._broadcast(pkt)
	return true

func _sync(co,k:String,force:=false)->void:
	var at:Vector3=positions[k]
	var old:Vector3=last_sent.get(k,Vector3.INF)
	if not force and old.distance_squared_to(at)<.04:return
	last_sent[k]=at
	# SYNC previously left the serial word unused. Send remaining mission
	# time in milliseconds, including on a new connection to an old wreck.
	var remaining:=clampi(ceili((float(deadlines.get(k,clock+WRECK_LIFE))-clock)*1000.),1,300000)
	_send(co,SYNC,k,stock[k],at,remaining)

func _retire(key:String,co=null)->void:
	if track.retired.has(key):return
	if co!=null:_send(co,SYNC,key,Vector2i.ZERO,positions.get(key,Vector3.ZERO),RETIRED)
	track.retire(key)
	for table in [stock,positions,opened,last_sent,reports,deadlines]:table.erase(key)
	for token in pending.keys():
		if pending[token].key==key:pending.erase(token)
	if waiting_key==key:
		awaiting=0
		waiting_key=""
	if current==key:
		current=""
		progress=-1.
		elapsed=0.

func receive(co,sender:int,b:PackedByteArray)->void:
	var sc=co.host.sc
	if not is_instance_valid(sc) or sc.get_instance_id()!=sid or not is_instance_valid(sc.get("weapons")):return
	var op:=int(b[12])
	var slot:=int(b[13])
	var seq:=b.decode_u32(8)
	var life:=b.decode_u16(36)
	if b[15]>1 or life==0:return
	var key:="%s:%d:%d:wreck"%["peer" if b[15] else "wing",b[14],life]
	var n:=Vector2i(b.decode_u32(28),b.decode_u32(32))
	if n.x<0 or n.y<0 or n.x>50000 or n.y>1000:return
	var at:=Vector3(b.decode_float(16),b.decode_float(20),b.decode_float(24))
	if not at.is_finite():return
	if track.retired.has(key):
		if co.net.is_host() and op==ASK and co.members.get(slot)==sender:
			_send(co,SYNC,key,Vector2i.ZERO,Vector3.ZERO,RETIRED,sender)
		return
	if co.net.is_host():
		if co.members.get(slot)!=sender or co.net.slot_of_peer(sender)!=slot:return
		if op==REPORT and slot==b[14] and b[15]==1:
			var remote=sc.remotes.get(slot)
			var current_life:=track.peer_life(slot)
			if not is_instance_valid(remote) or seq!=1 or life<current_life or life>current_life+1:return
			# The reliable snapshot can beat the native death/respawn packet.
			# Reports alone never create a hull or replenish a spent inventory.
			# Keep the count if the last live pose is stale. In that case the
			# game's confirmed wreck, not the reported point, supplies position.
			var located:bool=not remote.alive or remote.phase!="mech" or remote.pos.distance_to(at)<200.
			if reports.has(key):
				# An ejected hull can keep falling. Move the hull only, never
				# restore rounds from another copy of its original snapshot.
				if located:reports[key].at=at
				return
			reports[key]={"count":n}
			if located:reports[key].at=at
			if stock.has(key) and not opened.has(key):
				stock[key]=n
				if located:positions[key]=at
				_sync(co,key,true)
			return
		if not stock.has(key) or not positions.has(key):return
		var token:=Vector2i(slot,seq)
		if op==RECEIPT and pending.has(token):
			var held:Dictionary=pending[token]
			if held.key!=key or n.x>held.count.x or n.y>held.count.y:return
			stock[key]+=held.count-n
			pending.erase(token)
			if n!=Vector2i.ZERO:opened[key]=true
			_sync(co,key,true)
			return
		if op!=ASK or seq<=applied.get(slot,0):return
		applied[slot]=seq
		var remote=sc.remotes.get(slot)
		var grant:=Vector2i.ZERO
		if is_instance_valid(remote) and remote.alive and remote.phase=="mech" and _inside(remote,positions[key]) and not (slot==b[14] and b[15]==1):
			grant=n.min(stock[key])
			if grant!=Vector2i.ZERO:
				# Reserve before sending so simultaneous claims cannot duplicate ammo.
				pending[token]={"key":key,"count":grant}
				stock[key]-=grant
				_sync(co,key,true)
		if not _send(co,GRANT,key,grant,positions[key],seq,sender) and pending.has(token):
			stock[key]+=pending[token].count
			pending.erase(token)
			_sync(co,key,true)
	elif sender==1:
		if op==SYNC:
			if seq==RETIRED:
				_retire(key)
				return
			if seq>0 and seq<=300000:deadlines[key]=clock+seq*.001
			positions[key]=at
			stock[key]=n
			if b[38]:opened[key]=true
		elif op==GRANT and seq>0 and awaiting==seq and waiting_key==key:
			awaiting=0
			waiting_key=""
			var taken:=Vector2i.ZERO
			if n!=Vector2i.ZERO:
				if _ready_to_take(sc.player) and _inside(sc.player,at):taken=_give(sc,n,co,key)
				_send(co,RECEIPT,key,taken,at,seq,1)

func _report(sc,co,p)->void:
	# No living pilot's reserve or position needs to be broadcast. Freeze
	# one count per lost TSF, even if it falls away from the ejected pilot.
	var key:=track.local_wreck
	if track.retired.has(key):return
	var first:=reported_key!=key
	var pos:Vector3=p.pos
	if p.phase!="mech" and p.get("mech_pos") is Vector3 and p.mech_pos.is_finite():pos=p.mech_pos
	if not first and last_pos.distance_squared_to(pos)<.04:return
	var n:=Ammo.available(sc.weapons) if first else local_stock
	if not co.net.is_host() and not _send(co,REPORT,key,n,pos,1,1):return
	reported_key=key
	local_stock=n
	last_pos=pos

func tick(sc,dt:float,co,en:bool)->void:
	if not is_instance_valid(sc.get("weapons")) or not is_instance_valid(sc.get("player_model")):return
	if sid!=sc.get_instance_id():
		reset()
		sid=sc.get_instance_id()
	if sc.get("world_stopped")==true or sc.get_tree().paused:return
	var p=sc.player
	if not p.get("slot") is int:return
	english=en
	var online:bool=co.net.online()
	var linked:bool=online and co.active and co.host.sc==sc
	var authority:bool=not online or (linked and co.net.is_host())
	if linked and co.epoch!=epoch:
		epoch=co.epoch
		last_sent.clear()
		applied.clear()
		awaiting=0
		waiting_key=""
		local_stock=Vector2i(-1,-1)
		reported_key=""
		last_pos=Vector3.INF
	Ammo.tick(sc.weapons)
	clock+=dt
	# Expiry follows battle time. Pause, loading and stopped worlds do not count.
	var expired:=false
	for k in deadlines:
		if clock+.00001>=deadlines[k]:
			expired=true
			break
	if expired:
		for key in deadlines.keys():
			if clock+.00001>=deadlines[key]:_retire(key,co if linked and authority else null)
	var poll:=clock>=next_poll
	if poll:next_poll=clock+.1
	var tracked:=track.tick(sc,dt)
	for old in track.replaced:
		_retire(old,co if linked and authority else null)
	if linked and not track.local_wreck.is_empty() and (poll or track.local_wreck!=reported_key):_report(sc,co,p)
	var best:=""
	var d2:=INF
	var room:=Vector2i(-1,-1)
	rows=[]
	for row in tracked:
		var k:String=row.id
		if row.kind=="wreck":
			if not deadlines.has(k):deadlines[k]=clock+WRECK_LIFE
			if authority:
				var report:Dictionary=reports.get(k,NO_REPORT)
				positions[k]=report.get("at",row.pos)
				if not stock.has(k):
					var count:=Vector2i(row.reserve36,row.reserve120)
					if row.source=="peer":
						count=local_stock.max(Vector2i.ZERO) if row.slot==p.slot else report.get("count",Vector2i.ZERO)
					stock[k]=count
				if linked and poll:_sync(co,k)
			if positions.has(k):row.pos=positions[k]
			if row.slot==p.slot:continue
			var have:Vector2i=stock.get(k,Vector2i.ZERO)
			if have==Vector2i.ZERO:continue
			if not awaiting and _ready_to_take(p) and _inside(p,row.pos):
				if room.x<0:room=Ammo.room(sc.weapons)
				var off:Vector3=p.pos-row.pos
				var sq:=off.x*off.x+off.z*off.z
				if sq<d2 and room.min(have)!=Vector2i.ZERO:
					d2=sq
					best=k
		if row.slot!=p.slot:rows.append(row)
	if best!=current:
		current=best
		elapsed=0.
	progress=-1.
	if not current.is_empty():
		elapsed+=dt
		var duration:=2. if opened.has(current) else 4.
		progress=minf(elapsed/duration,1.)
		if elapsed+.00001>=duration:
			if authority:
				var got:=_give(sc,stock[current],co,current)
				stock[current]-=got
				if got!=Vector2i.ZERO:opened[current]=true
				if linked:_sync(co,current,true)
			elif linked:
				request+=1
				if _send(co,ASK,current,room,positions[current],request,1):
					awaiting=request
					waiting_key=current
			elapsed=0.
			current=""
			progress=-1.
	ui.tick(sc,rows,progress,english)
