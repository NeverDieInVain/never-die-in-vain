extends Node
## J-20 uses the current Co-op session and seats. Peers send poses only.
## Every receiving pilot rebuilds the native arm/rail chains and white trails.
## Only the authority traces extended edges and the two moving rear swords.
const LINK=preload("res://scripts/xinba/research/J20Link.gd")
const ARC=preload("res://scripts/xinba/research/J20Arc.gd")
const MOVES=["off","","noe","dash","spin","skill","rear"]
const QUAD:=1
const CUT:=2
const NOE:=4
const GROUND:=8
var _coop
var _local
var _epoch:=0
var _serial:=0
var _wave:=0
var _last:=[]
var _wait:=0.
var _inbox:={}
var _received:={}
var _samples:={}
var _contact:Dictionary={}
var _contact_serial:=-1
var rigs:={}

func _ready():
	process_physics_priority=14501
	process_priority=14501
	process_mode=Node.PROCESS_MODE_PAUSABLE
	_coop=get_parent().get_node("SpecialWeapons").coop
	_local=get_parent().get_node("J20Link")
	get_tree().physics_frame.connect(_unpose)
	get_tree().process_frame.connect(_unpose)

func _unpose():
	for rig in rigs.values():rig._unpose()

func _drop(seat:int):
	_samples.erase(seat)
	_inbox.erase(seat)
	if rigs.has(seat):
		var rig=rigs[seat]
		rig._reset()
		rig.free()
		rigs.erase(seat)

func reset():
	_contact={}
	_contact_serial=-1
	for seat in rigs.keys():_drop(seat)
	_inbox.clear()
	_received.clear()
	_samples.clear()
	_epoch=0
	_serial=0
	_wave=0
	_wait=0.
	_last.clear()

func _exit_tree():
	reset()
	_coop=null
	_local=null

func _sync():
	if _epoch!=_coop.epoch:
		reset()
		_epoch=_coop.epoch

func confirm_contact(serial:int,victim:int):
	if _epoch!=_coop.epoch or _coop.net.is_host() or serial!=_contact_serial or _contact.get("id",-1)!=victim:return
	var sc=_coop.host.sc
	if is_instance_valid(sc) and sc==get_tree().current_scene and is_instance_valid(sc.swarm) and sc.swarm.has_method("xb_finish_spin"):
		sc.swarm.xb_finish_spin(_contact,victim)
	_contact_serial=-1
	_contact={}

func _publish(dt:float,sc):
	var live:bool=_local._unit!=0 and is_instance_valid(sc.player_model) and sc.player_model.get_instance_id()==_local._unit
	var move:int=MOVES.find("rear" if _local._rear_combo else _local._motion) if live else 0
	if move<0:return
	if move==0 and (_last.is_empty() or _last[0]==0):return
	var flags:=0
	if live:
		if _local._four:flags|=QUAD
		if not _local.segments.is_empty():flags|=CUT
		if sc.player.noe:flags|=NOE
		if _local._ground_turn:flags|=GROUND
		# Upper bits describe the active native move. The server builds
		# the sweep; clients never specify its size, targets or damage.
		flags|=_local._arc<<4
	var key=[move,_local._seq,flags]
	var change:bool=key!=_last
	_wait-=dt
	if not change and _wait>.00001:return
	if _last.is_empty() or move!=_last[0] or _local._seq!=_last[1]:_wave+=1
	_last=key
	_wait=1./30. if move>=3 else (.05 if move==2 else .19)
	if (flags&CUT) and (move>=4 or flags>>4):_wait=1./60.
	_serial+=1
	var n=_coop.net
	# No client-supplied victim or velocity. Associate the existing pose
	# serial with this frame's local, verified native collision, if any.
	if not n.is_host() and (flags>>4) in [ARC.AIR,ARC.ROLL] and is_instance_valid(sc.swarm) and sc.swarm.has_method("xb_spin_contact"):
		var contact:Dictionary=sc.swarm.xb_spin_contact()
		if not contact.is_empty():
			_contact=contact
			_contact_serial=_serial
	var b:PackedByteArray=_coop._packet(_coop.J20_EDGE if change else _coop.J20_POSE,n.my_slot,_serial,move,flags)
	b.resize(58)
	if move>=2 or (move==1 and (_local._hands>0. or _local._open>0.)):
		var torso:Node3D=sc.player_model.torso
		var hips:Node3D=torso.get_parent()
		for j in 3:
			b.encode_s16(40+2*j,clampi(roundi(hips.position[j]*1024.),-32767,32767))
			b.encode_s16(46+2*j,clampi(roundi(hips.rotation[j]*10000.),-31416,31416))
			b.encode_s16(52+2*j,clampi(roundi(torso.rotation[j]*10000.),-31416,31416))
	b.encode_u16(16,_wave&65535)
	var phase:=clampi(roundi(_local._u*65535.),0,65535)
	b[18]=phase>>8
	b[21]=phase&255
	b[19]=clampi(roundi(_local._open*255.),0,255)
	b[20]=clampi(roundi(_local._hands*255.),0,255)
	if move>=4:
		# Wrist offsets and UNIT blade axes in the rig's local frame. There
		# is no world position, reach, victim, damage or score in the packet.
		var m=sc.player_model
		_local._pose(m)
		var inv:Basis=m.global_basis.orthonormalized().inverse()
		for i in 2:
			var sword:Node3D=_local._swords[i]
			var wrist:Vector3=inv*(sword.get_parent().global_position-m.arms[i].global_position)
			var axis:Vector3=inv*(sword.to_global(LINK.TIP)-sword.global_position).normalized()
			for j in 3:
				b.encode_s16(22+9*i+2*j,clampi(roundi(wrist[j]*1024.),-32767,32767))
				b.encode_s8(28+9*i+j,clampi(roundi(axis[j]*127.),-127,127))
		_local._unpose()
	if n.is_host():_coop._broadcast(b)
	else:_coop._send(1,b)

func _pilot(sc,seat:int):
	var pilot=sc.remotes.get(seat)
	if not is_instance_valid(pilot) or not pilot.alive or pilot.phase!="mech" or pilot.locked_out:return null
	var m=pilot.get("model")
	if not is_instance_valid(m) or not m.is_inside_tree() or m.style_id()!="j20":return null
	if not m.sword_held or not m.sword2_held:return null
	if not is_instance_valid(m.sword_node()) or not is_instance_valid(m.sword2_node()):return null
	return pilot

func _quad(m)->bool:
	if m.livery.get("pintle","")!="dualsword":return false
	var rails=m.style_state.get("v3_pint",[])
	if rails.size()<2:return false
	for i in 2:
		var row=rails[i]
		if not row is Dictionary or not is_instance_valid(row.get("link")) or not is_instance_valid(row.get("slide")):return false
		if not is_instance_valid(row.get("sword")) or not row.sword.visible:return false
	return true

func receive(sender:int,seat:int,b:PackedByteArray):
	if not _coop.active or not _coop.j20_enabled or b.size()!=58:return
	var n=_coop.net
	if seat==n.my_slot or not _coop.members.has(seat):return
	if n.is_host():
		if _coop.members[seat]!=sender or n.slot_of_peer(sender)!=seat or not _coop.j20_peers.get(seat,false):return
	elif sender!=1:return
	_sync()
	var serial:=b.decode_u32(8)
	if serial<=int(_received.get(seat,0)):return
	var move:=int(b[14])
	var flags:=int(b[15])
	var arc:=flags>>4
	if move>=MOVES.size() or arc>ARC.LOOP:return
	if arc!=ARC.NONE:
		if not (flags&QUAD) or not (flags&CUT) or flags&GROUND:return
		if move!=(2 if arc==ARC.ROLL else 5):return
		if arc==ARC.AIR and (b[18]<20 or b[18]>235):return
	if move==0:
		_received[seat]=serial
		_drop(seat)
	else:
		var pilot=_pilot(_coop.host.sc,seat)
		if not is_instance_valid(pilot):return
		var quad:=bool(flags&QUAD)
		if quad and not _quad(pilot.model):return
		if flags&GROUND and move!=4:return
		if move==2 and not (flags&NOE):return
		if move==1 and flags&CUT:return
		if move==6 and flags&CUT and not quad:return
		var body:=[]
		if move>=2 or (move==1 and (b[19]!=0 or b[20]!=0)):
			var off:=Vector3.ZERO
			var base:=Vector3.ZERO
			var bend:=Vector3.ZERO
			for j in 3:
				off[j]=float(b.decode_s16(40+2*j))/1024.
				base[j]=float(b.decode_s16(46+2*j))/10000.
				bend[j]=float(b.decode_s16(52+2*j))/10000.
			if off.y<4. or off.y>15. or absf(off.x)>3.5 or absf(off.z)>4.:return
			body=[off,base,bend]
		var arms:=[]
		if move>=4:
			for i in 2:
				var wrist:=Vector3.ZERO
				var axis:=Vector3.ZERO
				for j in 3:
					wrist[j]=float(b.decode_s16(22+9*i+2*j))/1024.
					axis[j]=float(b.decode_s8(28+9*i+j))/127.
				if absf(axis.length_squared()-1.)>.04 or wrist.length_squared()>144.:return
				arms.append([wrist,axis.normalized()])
		_received[seat]=serial
		# ENet can deliver several poses before a single physics frame.
		# Preserve a bounded number of fast cutting edges for the server.
		if n.is_host() and _inbox.has(seat):
			var old:Dictionary=_inbox[seat]
			if old.age==0. and (old.move>=4 or old.flags>>4) and (old.flags&CUT):
				if not _samples.has(seat):_samples[seat]=[]
				var backlog:Array=_samples[seat]
				if backlog.size()>=4:backlog.pop_front()
				backlog.append(old)
		_inbox[seat]={"serial":serial,"age":0.,"move":move,"flags":flags,"wave":b.decode_u16(16),"u":float(b[18]*256+b[21])/65535.,"open":b[19]/255.,"hands":b[20]/255.,"arms":arms,"body":body}
	if n.is_host():
		for peer in _coop.members.values():
			if peer!=1 and peer!=sender:_coop._send(peer,b)

func _advance(sc,seat:int,dt:float):
	var state:Dictionary=_inbox[seat]
	var first_sample:bool=state.age==0.
	state.age+=dt
	var pilot=_pilot(sc,seat)
	if state.age>.45 or not is_instance_valid(pilot) or not _coop.members.has(seat):
		_drop(seat)
		return
	var m=pilot.model
	var flags:int=state.flags
	var quad:=bool(flags&QUAD)
	if quad and not _quad(m):
		_drop(seat)
		return
	if not rigs.has(seat):rigs[seat]=LINK.new()
	var rig=rigs[seat]
	if rig._unit!=m.get_instance_id():
		rig._reset()
		rig._unit=m.get_instance_id()
	rig._resolve(m)
	if rig._four!=quad:rig._ribbon.reset()
	rig._four=quad
	rig._motion="skill" if state.move==6 else MOVES[state.move]
	rig._rear_combo=state.move==6
	rig._ground_turn=bool(flags&GROUND)
	rig._open=state.open if quad else 0.
	if state.move==2 and not quad and rig._hands>0.:rig._ribbon.reset()
	rig._hands=0. if state.move==2 and not quad else state.hands
	rig._u=state.u
	rig._arm_pose=state.arms
	rig._body_pose=state.body
	rig._seq=state.wave
	rig._phase=state.u
	if rig._rear_combo:
		var u:float=state.u
		rig._phase=clampf((u-.12)/.37,0.,1.) if u<.49 else clampf((u-.49)/.318,0.,1.)
	var cruise:bool=state.move in [2,3]
	var noe:bool=bool(flags&NOE) and pilot.noe
	rig._reach=1.
	if state.move==4:rig._reach=1.4 if quad else 1.25
	elif cruise and noe:rig._reach=1.2
	rig.segments.clear()
	rig._arc=ARC.NONE
	# Suppress stale contact promptly even if the last pose is held briefly.
	var fresh:bool=state.age<=(.24 if state.move==2 and flags<16 else .115)
	if flags&CUT and fresh and (state.move!=2 or (noe and not pilot.grounded)):
		rig._arc=flags>>4
		rig._pose(m)
		rig._sim_pose=Transform3D(Basis(Vector3.UP,pilot.yaw),pilot.pos)
		rig._sample(rig.segments,rig._sim_pose*m.global_transform.affine_inverse())
		rig._unpose()
	if _coop.net.is_host():
		rig._hits.tick(sc,rig.segments,rig._motion,rig._seq,dt,seat,rig._arc,rig._sim_pose)
		# A held or extrapolated pose is not a same-frame confirmation.
		if first_sample and state.has("serial"):
			for victim in rig._hits.spin_fallen:
				var reply:PackedByteArray=_coop._packet(_coop.J20_CONTACT,seat,state.serial)
				reply.encode_u32(16,victim)
				_coop._send(_coop.members[seat],reply)

func _physics_process(dt):
	if _coop==null or not _coop.active or not _coop.j20_enabled or not _coop.net.online():
		if _epoch!=0:reset()
		return
	var sc=_coop.host.sc
	if not is_instance_valid(sc) or sc!=get_tree().current_scene or not sc.is_node_ready():return
	_sync()
	_publish(dt,sc)
	for seat in _inbox.keys():
		if _samples.has(seat):
			var current=_inbox[seat]
			var samples=_samples[seat]
			_samples.erase(seat)
			for pose in samples:
				_inbox[seat]=pose
				_advance(sc,seat,0.)
				if not _inbox.has(seat):break
			if not _inbox.has(seat):continue
			_inbox[seat]=current
		_advance(sc,seat,dt)

func _process(dt):
	if rigs.is_empty() or not _coop.active:return
	var sc=_coop.host.sc
	if not is_instance_valid(sc) or sc!=get_tree().current_scene or not is_instance_valid(sc.get("world_root")):return
	for seat in rigs:
		var pilot=_pilot(sc,seat)
		var rig=rigs[seat]
		if is_instance_valid(pilot) and pilot.model.get_instance_id()==rig._unit:
			rig._render(pilot.model,sc.world_root,dt)
