extends RefCounted
## Keep a personal breakdown while the host still knows the target class.
## The local account only credits an actual personal debrief.
const NAMES:=["soldier","tank","grappler","destroyer","fort","laser","heavy_laser"]
const MAP:={"warrior":0,"soldier":0,"tank":1,"grappler":2,"destroyer":3,"fort":4,"fortress":4,"laser":5,"heavy":6,"heavy_laser":6,"heavy laser":6,"h_laser":6,"laser_heavy":6}
var scene
var host
var counted:Dictionary={}
var totals:Dictionary={}
var sent:Dictionary={}
var variants=preload("res://scripts/xinba/research/BigContacts.gd").new()
var forts:Array=[]
# Parallel to forts. Only _track_actor and _watch_forts change their order.
var _heavy:=PackedByteArray()
var _watched_world:Node
var _debrief_scanned:=false
var scanned:=0
var next_sync:=0
var next_scan:=0
var trace:=false

# The room can fill a vacated slot mid-sortie. Same-peer resyncs send
# the same absolute counts. Keep a displaced pilot's record for this scene only.
var _seat_peers:Dictionary={}
var _away:Dictionary={}

func _bind_seat(slot:int)->bool:
	var peer:=int(host.net.roster.get(slot,{}).get("peer",0))
	if peer<=0:return false
	var prev:=int(_seat_peers.get(slot,0))
	if prev==peer:return true
	if prev>0 and totals.has(slot):_away[Vector2i(slot,prev)]=totals[slot]
	_seat_peers[slot]=peer
	sent.erase(slot)
	totals.erase(slot)
	var key:=Vector2i(slot,peer)
	if _away.has(key):
		totals[slot]=_away[key]
		_away.erase(key)
	# Native kill counters may still contain the previous occupant's score.
	counted[slot]=int(host.game.stats.get(slot,{}).get("kills",0))
	return true

func start(xp,stage)->void:
	if is_instance_valid(scene) and scene==stage:
		# A replacement weapon node must participate in the same tally.
		if xp.net.online() and xp.net.is_host() and is_instance_valid(stage.get("weapons")) and "xb_tally" in stage.weapons and stage.weapons.xb_tally!=self:
			stage.weapons.xb_tally=self
		return
	scene=stage
	host=xp
	_seat_peers.clear()
	_away.clear()
	counted.clear()
	totals.clear()
	sent.clear()
	variants.clear()
	forts.clear()
	_heavy.clear()
	_debrief_scanned=false
	scanned=0
	next_sync=0
	next_scan=0
	trace="--reward-log" in OS.get_cmdline_user_args()
	if not is_instance_valid(stage.get("swarm")):return
	if not xp.net.online() or xp.net.is_host():
		_snapshot()
		stage.swarm.killed.connect(_kill.bind(stage.get_instance_id()))
		_bind_world(stage.world_root)
		if xp.net.online() and is_instance_valid(stage.get("weapons")) and "xb_tally" in stage.weapons:
			stage.weapons.xb_tally=self

func _bind_world(world:Node)->void:
	if is_instance_valid(_watched_world) and _watched_world.child_entered_tree.is_connected(_track_actor):
		_watched_world.child_entered_tree.disconnect(_track_actor)
	variants.clear()
	_watched_world=world
	if is_instance_valid(world):world.child_entered_tree.connect(_track_actor)
	next_scan=0
	_debrief_scanned=false

func _track_actor(f:Node)->void:
	var script=f.get_script()
	if not script:return
	var path:String=script.resource_path
	if f.has_meta("big_beta"):variants.track(f,path)
	if not path.ends_with("fort_class.gd") and not path.ends_with("heavy_laser.gd"):return
	if not f.has_meta("_xb_watch"):
		f.set_meta("_xb_watch",true)
		forts.append(f)
		_heavy.append(int(path.ends_with("heavy_laser.gd")))

# The native tracer step is synchronous. New actors only append, while the
# tally tick removes entries between steps. Only bits recorded before a step
# are eligible afterwards, even if a hit spawns another actor immediately.
const MASK_LIMIT:=63
func tracer_mask()->int:
	var mask:=0
	for i in forts.size():
		var f=forts[i]
		if is_instance_valid(f) and (f.hp>0. if _heavy[i] else not f.dead):
			mask|=1<<i
	return mask

func credit_tracer(slot:int,mask:int)->void:
	var i:=0
	while mask!=0:
		if mask&1:
			var f=forts[i]
			if is_instance_valid(f) and (f.hp<=0. if _heavy[i] else f.dead):
				f.set_meta("_xb_owner",slot)
				if trace:print("TALLY AP ",slot," ",f.name)
		mask>>=1
		i+=1

func _fallen(f:Node)->bool:
	return f.hp<=0. if f.get_script().resource_path.ends_with("heavy_laser.gd") else f.dead

func live_actors()->Array:
	var live:=[]
	for f in forts:
		if is_instance_valid(f) and not _fallen(f):live.append(f)
	return live

func credit_fallen(slot:int,live:Array)->void:
	for f in live:
		if is_instance_valid(f) and _fallen(f):
			f.set_meta("_xb_owner",slot)
			if trace:print("TALLY AP ",slot," ",f.name)

func _snapshot()->int:
	var found:=0
	for slot in host.game.stats:
		if int(slot)<=0:continue
		var kills:=int(host.game.stats[slot].get("kills",0))
		if kills>int(counted.get(slot,0)):
			found=int(slot) if found==0 else -1
		counted[slot]=kills
	return found
func add(slot:int,k:int)->void:
	if slot<1 or k<0:return
	if host.net.online() and not _bind_seat(slot):return
	if not totals.has(slot):totals[slot]=[0,0,0,0,0,0,0]
	totals[slot][k]+=1
	if trace:print("TALLY ",slot," ",NAMES[k]," ",totals[slot])
func _kill(kind,pos:Vector3,instance:int)->void:
	if not is_instance_valid(scene) or scene.get_instance_id()!=instance:return
	var slot:=_snapshot()
	var key:String=str(kind).to_lower()
	if slot>0 and MAP.has(key):add(slot,MAP[key])
	elif trace:print("TALLY unmatched ",slot," ",key," ",pos)

func _watch_forts()->void:
	if not is_instance_valid(scene.world_root):return
	if not is_instance_valid(_watched_world) or _watched_world!=scene.world_root:
		_bind_world(scene.world_root)
	var now:=Engine.get_physics_frames()
	if not host.results:_debrief_scanned=false
	# Force one last discovery before settlement. Keep tracking late arrivals,
	# deaths and reliable sends, without scanning a frozen world every tick.
	if (host.results and not _debrief_scanned) or (not host.results and now>=next_scan):
		_debrief_scanned=host.results
		next_scan=now+15
		if not variants.actors.is_empty() or not variants.forts.is_empty():variants.prune(scene.world_root)
		for f in scene.world_root.get_children():_track_actor(f)
	for i in range(forts.size()-1,-1,-1):
		var f=forts[i]
		if not is_instance_valid(f):
			forts.remove_at(i)
			_heavy.remove_at(i)
			continue
		var heavy:bool=_heavy[i]!=0
		if (heavy and f.hp<=0.) or (not heavy and f.dead):
			var owner:=int(f.get_meta("_xb_owner",0))
			if owner<=0 and float(f._my_hit_t)>=0.:owner=host.net.my_slot
			if owner>0:add(owner,6 if heavy else 4)
			forts.remove_at(i)
			_heavy.remove_at(i)

func tick(coop)->void:
	if not is_instance_valid(scene) or (host.net.online() and not host.net.is_host()):return
	if host.net.online():
		for seat in host.net.sortie_group:_bind_seat(seat)
	_watch_forts()
	if not coop.active:return
	var frame:=Engine.get_physics_frames()
	if frame<next_sync and not host.results:return
	next_sync=frame+3
	for slot in coop.members:
		if slot==host.net.my_slot or not totals.has(slot):continue
		if not _bind_seat(slot) or _seat_peers[slot]!=coop.members[slot] or not totals.has(slot):continue
		var values:Array=totals[slot]
		if sent.get(slot,[])==values:continue
		var b:PackedByteArray=coop._packet(coop.TALLY,slot,values[0])
		for i in 6:b.encode_u32(16+4*i,values[i+1])
		if coop._send(coop.members[slot],b):sent[slot]=values.duplicate()

func receive(slot:int,b:PackedByteArray)->void:
	if host==null or not _bind_seat(slot):return
	var values:=[b.decode_u32(8)]
	for i in 6:values.append(b.decode_u32(16+4*i))
	for i in values.size():
		if values[i]>1000000 or (totals.has(slot) and values[i]<totals[slot][i]):return
	totals[slot]=values
	if trace:print("TALLY received ",slot," ",values)
