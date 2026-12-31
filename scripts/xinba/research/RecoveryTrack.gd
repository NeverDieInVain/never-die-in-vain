extends RefCounted
const Rescue=preload("res://scripts/xinba/research/RescueMarker.gd")
## Operates on simulation coordinates, before any render-origin shift.
## The owner of the inventory handles deductions. Never edit the wingman's guns.
var local_wreck := ""
var replaced:Array[String]=[]
var rows:Array = []
var _scene_id := 0
var _seats:Dictionary = {}
var _seen:Dictionary = {}
const NO_SEAT:={}
var retired:Dictionary = {}
const HIDDEN:=&"_xb_expired_wreck"

func reset() -> void:
	local_wreck = ""
	replaced.clear()
	rows = []
	_seats.clear()
	retired.clear()
	_scene_id = 0

func _sum_positive(values) -> int:
	if not (values is Array or values is PackedInt32Array or values is PackedInt64Array):
		return 0
	var total := 0
	for amount in values:
		if amount is int or amount is float:
			total += maxi(0,int(amount))
	return total

func wing_ammo(w) -> Vector2i:
	# "rifle" and "cannon" contain the rounds *in* the guns and pylons.
	# The AI's 120 mm rounds are kept separately in the per-arm he array.
	var result := Vector2i(0,_sum_positive(w.get("he")))
	var gun = w.get("rgun")
	var mag = w.get("rmag")
	if gun is Dictionary and is_equal_approx(float(gun.get("cal",0)),1.0) and mag is int and mag>0:
		result.x = mag * _sum_positive(w.get("spare_mags"))
	return result

func _row(seat:Dictionary, kind:String, pos:Vector3, counts:Vector2i) -> void:
	rows.append({"id":seat.id+":"+kind,"slot":seat.slot,"source":seat.source,"kind":kind,
		"pos":pos,"label":seat.label,"enemy":seat.enemy,"reserve36":counts.x,"reserve120":counts.y})

func hide_hull(w,hull=null)->void:
	# Keep the mission actor alive. Its pilot, ejection capsule and rescue
	# logic have independent lifetimes and must never be hidden with the hull.
	if not is_instance_valid(w):return
	if hull==null:hull=w.get("model")
	if not hull is Node3D:hull=w.get("mech")
	if not hull is Node3D or not is_instance_valid(hull) or hull==w:return
	for prop in ["_pod","pod","_figure"]:
		var item=w.get(prop)
		if item is Node and is_instance_valid(item) and (item==hull or hull.is_ancestor_of(item)):return
	if hull.visible:
		hull.set_meta(HIDDEN,true)
		hull.hide()

func retire(key:String)->void:
	retired[key]=true
	for seat in _seats.values():
		if seat.down and seat.id+":wreck"==key:hide_hull(seat.get("actor"))

func peer_life(slot:int)->int:
	return int(_seats.get(slot,NO_SEAT).get("serial",0))

func _visit(w,slot:int,source:String,local_ai:bool,visited:Dictionary,own_model=null) -> void:
	if not is_instance_valid(w) or slot<0 or visited.has(slot):
		return
	var pos = w.get("sim_pos")
	if not pos is Vector3:pos=w.get("pos")
	if not pos is Vector3 or not pos.is_finite() or not w.get("alive") is bool:return
	visited[slot]=true
	# The wire/save id stays source:slot:serial. Only format it when
	# creating a seat. Negative keys reserve separate AI slots, including 0.
	var index := slot if source=="peer" else -1-slot
	var seat:Dictionary = _seats.get(index,NO_SEAT)
	var phase = w.get("phase")
	var pod:bool = phase=="pod"
	var on_foot:bool = phase=="foot" or phase=="scooter"
	# A voluntary exit has no destroyed hull. Replicas omit the dismounted
	# flag, but a pilot leaving a pod already has a tracked wreck.
	if on_foot and w.alive and not seat.get("down",false) and (w.get("dismounted")==true or w is RemotePilot):
		return
	if w.get("locked_out")==true and not seat.get("down",false):return
	var disabled:bool = not w.alive or pod or on_foot or w.get("_mech_dead")==true
	# A rescued / dead pilot can leave the pod. The old hull stays where it fell.
	if not seat.is_empty() and seat.down and phase!="mech":disabled=true
	if seat.is_empty() or (seat.down and not disabled):
		if not seat.is_empty():replaced.append(seat.wreck)
		if not disabled:
			var hull=own_model if own_model!=null else w.get("model")
			if not hull is Node3D:hull=w.get("mech")
			if hull is Node3D and is_instance_valid(hull) and hull.has_meta(HIDDEN):
				hull.remove_meta(HIDDEN)
				hull.show()
		var tag := source+":"+str(slot)
		var serial := int(seat.get("serial",0))+1
		var label = w.get("label")
		if not label is String or label.is_empty():label=w.get("callsign")
		if not label is String or label.is_empty():label="%02d"%slot
		seat={"source":source,"slot":slot,"id":tag+":"+str(serial),"serial":serial,"enemy":false,
			"label":label,"down":false,"pos":pos,"escaped":false,"counts":Vector2i.ZERO}
		seat.wreck=seat.id+":wreck"
		_seats[index]=seat
	if not disabled:
		seat.pos=pos
		return
	if not seat.down:
		seat.down=true
		# Use the game's own team/FFA and enemy-wing rules, including client
		# replicas that have a slot but no Wingman.hostile property.
		seat.enemy=own_model==null and (w.get("hostile")==true or TsfFight.is_hostile(w))
		if seat.enemy and seat.label=="UNKNOWN" and w.get("callsign") is String and not w.callsign.is_empty():
			seat.label=w.callsign
		if local_ai:seat.counts=wing_ammo(w)
	if pod:seat.was_pod=true
	if pod or on_foot:seat.escaped=true
	if seat.escaped:
		# Replicas have no mech_pos. Retain the last known position of their
		# intact mech until the owner supplies the authoritative wreck location.
		var hulk = w.get("_mech_pos") if local_ai else w.get("mech_pos")
		if hulk is Vector3 and hulk.is_finite():seat.pos=hulk
	else:
		seat.pos=pos
	seat.actor=w
	if own_model!=null:local_wreck=seat.wreck
	if retired.has(seat.wreck):
		hide_hull(w,own_model)
	else:
		_row(seat,"wreck",seat.pos,seat.counts)
	# Slot accuracy matters when Game.wing and remotes refer to the same seat.
	# A live foot actor can leave a fully visible, empty capsule behind.
	if own_model!=null or seat.enemy or not (pod or on_foot):return
	var person=Rescue.contact(slot)
	if not is_instance_valid(person):return
	var live=Rescue.location(person)
	if not live is Vector3:return
	if person.phase=="pod" and PodCarry.grabbable(person):
		_row(seat,"pod",live,Vector2i.ZERO)
	elif Rescue.pilot_phase(person):
		if seat.get("was_pod",false) or is_instance_valid(person.get("_pod")) or person.get("ejected")==true or person is RemotePilot:
			_row(seat,"pilot",live,Vector2i.ZERO)

func tick(sc,_dt:float) -> Array:
	if not is_instance_valid(sc) or not sc.is_inside_tree():
		reset()
		return rows
	if sc.get_instance_id()!=_scene_id:
		reset()
		_scene_id=sc.get_instance_id()
	rows=[]
	replaced.clear()
	var visited:=_seen
	visited.clear()
	var op=sc.get_node_or_null("K21Sortie")
	if is_instance_valid(op) and op.get("ready_teams")==true and op.get("team_a") is Array and op.get("team_b") is Array:
		for slot in [1,2,3,4]:
			if slot not in op.team_a and slot not in op.team_b:visited[slot]=true
	var player = sc.get("player")
	local_wreck=""
	if is_instance_valid(player) and player.get("slot") is int:
		# Local pilots leave the hull on the mission scene, not on their actor.
		_visit(player,player.slot,"peer",false,visited,sc.get("player_model"))
		visited[player.slot]=true
	# In co-op Game.wing includes the remote pilots too. Resolve remotes first
	# so the crew and its authority agree on each seat's type on every peer.
	var remotes = sc.get("remotes")
	if remotes is Dictionary and not remotes.is_empty():
		var net = sc.get_node_or_null("/root/Net")
		var group = net.get("sortie_group") if net else null
		for slot in remotes:
			if not slot is int:continue
			var ai:bool = group!=null and not group.is_empty() and not group.has(slot)
			_visit(remotes[slot],slot,"wing" if ai else "peer",false,visited)
	var game = sc.get_node_or_null("/root/Game")
	if game and game.get("wing") is Array:
		for w in game.wing:
			if is_instance_valid(w) and w.get("slot") is int:
				_visit(w,w.slot,"wing",true,visited)
	return rows
