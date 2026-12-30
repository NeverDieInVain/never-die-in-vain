extends RefCounted
## Per-sortie effects. TacOrders owns the command clock and validates requests.
## Damage, delivery rolls and wingman commands only run on the authority.
const BARRAGE:=0
const AL:=1
const DROP:=2
const FOLLOW:=3
const DEFEND:=4
const SHOTS:=12
const SALVO_RADIUS:=500.
const CLOUD_LIFE:=120.
const STOCK_CHAFF=preload("res://scripts/chaff.gd")
const DIAMOND:=[Vector3(-55,0,48),Vector3(55,0,48),Vector3(0,0,96)]

class Cover:
	extends "res://scripts/chaff.gd"
	func radius(cl:Dictionary)->float:
		# Stock entry() tests the inner 90% of the AL visual envelope.
		return 1000./.9 if cl.has("_xb_cover") else super.radius(cl)

class Delivery:
	extends "res://scripts/resupply.gd"
	var map_volley:=false
	const RackModel=preload("res://scripts/mech_model.gd")

	# Retry only the original loadout rejection. The stock rack still checks
	# the machine, arm, sword and hand restrictions against the issued rifle.
	func _gear_block(mo:RackModel,g:String)->String:
		var why:=super._gear_block(mo,g)
		if g not in ["rifle_l","rifle_r"] or why not in ["YOUR LOADOUT USES ANOTHER GUN","NOT WITH A TWO-HANDED GUN"]:return why
		var xp=get_node_or_null("/root/Xinba/XinbaResearch")
		if not is_instance_valid(xp):return why
		var next:Dictionary=xp.handgear.rack_loadout(mo,0 if g=="rifle_l" else 1)
		if next.is_empty():return why
		var old:Dictionary=mo.livery
		var two:bool=mo.gun_two_hand
		mo.livery=next
		mo.gun_two_hand=false
		why=super._gear_block(mo,g)
		mo.gun_two_hand=two
		mo.livery=old
		return why

	func _gear_grant(slot:int,i:int,g:String)->void:
		# Recheck the live pilot at grant time, including a network request
		# or a panel left open while moving away from the pod.
		if g in ["rifle_l","rifle_r"]:
			var pilot=m.player if slot==m.player.slot else m.remotes.get(slot)
			if is_instance_valid(pilot):
				if i<0 or i>=drops.size() or drops[i].is_empty():return
				var box:Dictionary=drops[i]
				if not pilot.alive or pilot.phase!="mech" or pilot.downed or pilot.pinned:return
				if s._flat(pilot.pos,box.pos)>=OPEN_R or Vector2(pilot.vel.x,pilot.vel.z).length()>=STILL:return
				# 0.7.11 lacks the 0.7.12 on_feet helper. Both versions
				# expose _still with the same native pilot row.
				if rack_kind(box)!="guns" or _rack_why(box,_still([slot,pilot.pos,pilot.vel,pilot.agl,true,pilot]))!="":return
		super._gear_grant(slot,i,g)

	func _gear_apply(slot:int,g:String,h:int)->void:
		# Both host and peers run this once, after the host spends one rifle.
		# Keep the vanilla swap, visual effects and ammo grant in one place.
		if g in ["rifle_l","rifle_r"] and h in [0,1]:
			var xp=get_node_or_null("/root/Xinba/XinbaResearch")
			if is_instance_valid(xp) and (slot==m.player.slot or xp.net.is_human(slot)):
				xp.handgear.issue_rack(xp,m,_pilot_model(slot),slot,h)
		super._gear_apply(slot,g,h)

	# 0.7.11 accounts for the two native pylons only. A Phase 3 support
	# cannon consumes a standard pylon fraction, never a 36 mm hip magazine.
	func _support_feeds()->Array:
		var out:=[]
		if not is_instance_valid(m) or not is_instance_valid(m.get("weapons")):return out
		var w=m.weapons
		if not is_instance_valid(w.get("aux")):return out
		for g in w.aux.guns:
			if g is Dictionary and g.get("mod","")=="amws120" and int(g.get("ammo",0))>0:out.append(g)
		return out
	# Keep guided weapons out of the native magazine, pylon and fuel budget.
	const RACK_COST:={"pod16":1,"mltms18":1,"phenix":2,"aim54cpp":2,"r376m":2,"xb_bmpt54":2,"xb_r77":0}
	var rack_fees:Dictionary={}
	var missile_units:Dictionary={}
	var _current_box:=""
	var _post_done:=false
	var _post_ammo:Dictionary={}
	var _post_watch:=0.
	func _priced_rack():
		if not is_instance_valid(m) or not is_instance_valid(m.get("weapons")):return null
		var rack=m.weapons.get("pauldron")
		return rack if is_instance_valid(rack) and RACK_COST.has(rack.id) else null
	func _fee(rack)->int:
		if rack==null or rack.left>=rack.cap or rack.get("p100")!=null:return 0
		return RACK_COST[rack.id]
	func missile_stock(key:String)->int:
		if missile_units.has(key):return missile_units[key]
		if key=="convoy":return 2
		if key.begins_with("fcp:"):return 6
		if key.begins_with("box:"):return 1
		return 0
	func local_need()->Dictionary:
		# The native 'top' flag treats even one missing shoulder missile as
		# a missing rifle magazine. Query the other pools independently.
		var rack=_priced_rack()
		var ammo:int=rack.left if rack!=null else 0
		if rack!=null:rack.left=rack.cap
		var need:Dictionary=super.local_need()
		if rack!=null:rack.left=ammo
		for g in _support_feeds():
			var gap:=clampf(1.-float(_pylon_rounds(g))/float(g.ammo),0.,1.)
			need.shells=maxf(float(need.get("shells",0.)),gap)
		var cost:=_fee(rack)
		if cost>0:need.xb_rack=cost
		return need
	func need_of(slot:int)->Dictionary:
		var nd:Dictionary=super.need_of(slot)
		var fee:=int(rack_fees.get(slot,0))
		if fee>0:
			nd=nd.duplicate()
			nd.xb_rack=fee
		return nd
	func _fits(nd:Dictionary,key:String)->bool:
		var cost:=int(nd.get("xb_rack",0))
		return cost>0 and cost<=missile_stock(key)
	func _can_load(nd:Dictionary,st:Dictionary)->bool:
		return super._can_load(nd,st) or _fits(nd,"convoy")
	func _wants_bay(nd:Dictionary,st:Dictionary)->bool:
		return super._wants_bay(nd,st) or _fits(nd,"convoy")
	func _can_take(d:Dictionary,nd:Dictionary)->bool:
		return super._can_take(d,nd) or (d.state in ["landed","open"] and _fits(nd,"box:"+str(d.i)))
	func _wants_from(nd:Dictionary,ld:Dictionary)->bool:
		if super._wants_from(nd,ld):return true
		if not nd.has("xb_rack"):return false
		for d in drops:
			if d.state in ["landed","open"] and is_same(d.load,ld):return _fits(nd,"box:"+str(d.i))
		return false
	func _dr_open_tick(d:Dictionary,dt:float)->void:
		_current_box="box:"+str(d.i)
		super._dr_open_tick(d,dt)
		_current_box=""
	func _give(slot:int,mags:int,shells:float,prop:float,src:String)->void:
		super._give(slot,mags,shells,prop,src)
		# Stock reports even a zero-magazine transfer on opening a container.
		if src.begins_with("canister") and not _current_box.is_empty():
			serve_missiles(slot,_current_box)
	func _bay_finish(b:Dictionary,why:String)->void:
		# A bay sends multiple deliveries. Charge once, after successful refit.
		if why=="done":serve_missiles(int(b.slot),"convoy")
		super._bay_finish(b,why)
	func serve_missiles(slot:int,key:String)->void:
		if not authority or slot<=0:return
		var orders=get_node_or_null("/root/Xinba/XinbaResearch/TacOrders")
		if not is_instance_valid(orders) or not orders.host:return
		var local:bool=slot==m.player.slot
		var cost:int=_fee(_priced_rack()) if local else int(rack_fees.get(slot,0))
		if cost<=0 or cost>missile_stock(key):return
		if not local and (orders.solo or not orders.coop.active or not orders.coop.members.has(slot)):return
		if local:
			var rack=_priced_rack()
			rack.refill()
			if rack.left!=rack.cap:return
		else:
			rack_fees[slot]=0
		missile_units[key]=missile_stock(key)-cost
		orders.send_missile_balance(key,slot,cost)
	func _apply_local(mags:int,shells:float,prop:float,src:String)->void:
		var rack=_priced_rack()
		if rack!=null and (src in ["frame","bay"] or src.begins_with("canister")):
			# Filling an ordinary magazine must never also fill a shoulder rack.
			m.weapons.pauldron=null
			super._apply_local(mags,shells,prop,src)
			m.weapons.pauldron=rack
		else:
			super._apply_local(mags,shells,prop,src)
		if shells<=0.:return
		for g in _support_feeds():
			var cur:=int(_pylon_rounds(g))
			var target:=mini(int(g.ammo),cur+roundi(float(g.ammo)*clampf(shells,0.,1.)))
			if target>cur:_fill_pylon(g,target-cur)
	# FCP service rebuilds the local machine and replaces the pauldron again
	# on the following frame. Retain its spent cells until the host pays.
	func post_tick(post,dt:float)->void:
		var rack=_priced_rack()
		if not is_instance_valid(post) or rack==null:return
		if not post._bay_done:
			_post_done=false
			if _post_watch<=0.:
				# A pilot can leave mid-service, reload elsewhere and come
				# back. Never restore cells from that earlier visit.
				if post._bay_t<=0. or rack.left>=rack.cap:
					_post_ammo.clear()
				elif (_post_ammo.is_empty() or _post_ammo.id!=rack.id or _post_ammo.left!=rack.left
						or _post_ammo.next!=rack._next or _post_ammo.used!=rack._used):
					_post_ammo={"id":rack.id,"left":rack.left,"used":rack._used.duplicate(),"next":rack._next}
		elif not _post_done:
			_post_done=true
			if _post_ammo.is_empty() or _post_ammo.id!=rack.id:return
			var near:Array=post._nearest_fcp(m.player.pos)
			if near.size()<2 or int(near[0])<0:return
			var key:="fcp:"+str(int(near[0]))
			if authority and missile_stock(key)>=_fee(rack) and _fee(rack)>0:
				serve_missiles(int(m.player.slot),key)
				_post_ammo={}
			else:_post_watch=0.55
		if _post_watch>0.:
			_post_watch-=dt
			if not _post_ammo.is_empty() and _post_ammo.id==rack.id and rack.left>_post_ammo.left:
				rack.left=_post_ammo.left
				rack._used=_post_ammo.used.duplicate()
				rack._next=_post_ammo.next
			if _post_watch<=0.:_post_ammo={}
	func receive_refill(key:String,cost:int)->void:
		if key.begins_with("fcp:"):
			_post_watch=0.
			_post_ammo={}
		var rack=_priced_rack()
		if cost>0 and cost==_fee(rack):rack.refill()
	func _dr_spawn(list:Array)->void:
		# _fire builds these records and then sends this same list in dr_fire.
		# Adjust the flight leg only. Keep the native trajectory, dispersion,
		# laser checks, terminal braking, damage, stock and interaction logic.
		if map_volley:
			for row in list:
				if row.size()<17:continue
				# Time from 160 m separation to touchdown, measured in 0.7.11.
				# Include a few ticks of margin for the ground probe.
				var brake:float=4.78 if row[12]==0 else (4.08 if row[12]==1 else 2.98)
				row[8]=maxf(1.,20.-brake-float(row[1]))
		super._dr_spawn(list)

var scene
var game
var net
var terrain
var rs
var auxiliary
var owned_rs:=false
var delivery_story
var drop_sent:=false
var cover_node
var clouds:Array=[]
var formation:Dictionary={}
var command:=-1
var destination:=Vector3.ZERO
var next_post:=0.

func setup(xp,sc)->void:
	scene=sc
	game=xp.game
	net=xp.net
	terrain=sc.get_node("/root/Terrain")
	# Peers need the radio receiver before the native dr_fire event arrives.
	# Most missions already have one. Keep their original node and inventory.
	_setup_delivery()

func _host()->bool:
	return not net.online() or net.is_host()

func _valid(p:Vector3)->bool:
	return p.is_finite() and terrain.in_bounds(p.x,p.z) and is_finite(terrain.ground(p))

func can_issue(kind:int,position:Vector3)->bool:
	if not is_instance_valid(scene) or not _host():return false
	if kind==FOLLOW:return is_instance_valid(scene.player) and scene.player.alive and not _wing().is_empty()
	if not _valid(position):return false
	match kind:
		BARRAGE:
			return is_instance_valid(scene.allies) and scene.allies.authority and scene.allies.has_method("_launch")
		AL:
			return is_instance_valid(game.chaff) and game.chaff.get_script()==Cover and game.chaff.clouds.size()<STOCK_CHAFF.AL_CLOUDS
		DROP:
			return not drop_sent and is_instance_valid(rs) and rs.authority and rs.get_script()==Delivery and terrain.water_depth(position.x,position.z)<=0.
		DEFEND:return not _wing().is_empty()
	return false

func prepare(kind:int,position:Vector3,late:float=0.)->void:
	if not is_instance_valid(scene):return
	if kind==BARRAGE and _host():_salvo(position,late)
	if kind==DROP and _host() and not drop_sent and is_instance_valid(rs):
		drop_sent=true
		if rs.get_script()==Delivery:
			rs.map_volley=true
			rs._fire(position,3,{"delay":0.})
			rs.map_volley=false

func execute(kind:int,position:Vector3,late:float=0.)->void:
	if not is_instance_valid(scene):return
	# The stock flight simulation already handles the other arrivals.
	if kind==AL and late<CLOUD_LIFE:_cover(position,late)
	if _host() and kind in [DEFEND,FOLLOW]:
		command=kind
		destination=position
		_update_wing()

func tick(dt:float)->void:
	if not is_instance_valid(scene):return
	if rs==null:_setup_delivery()
	# In a rendered mission the story can finish loading after the map.
	# Prefer its receiver once available. Never switch a flight in progress.
	if owned_rs and not drop_sent and is_instance_valid(rs) and rs.drops.is_empty():
		var native_story=scene.get("story")
		if is_instance_valid(native_story) and is_instance_valid(native_story.get("rs")) and native_story.rs!=rs:
			_release_delivery()
			_setup_delivery()
	if is_instance_valid(auxiliary) and is_instance_valid(rs):
		# (the HUD and radio can come after the map)
		if not is_instance_valid(auxiliary.hud):auxiliary.hud=scene.hud
		if not is_instance_valid(auxiliary.radio):auxiliary.radio=scene.radio
		if is_instance_valid(auxiliary.hud):rs.tick(dt)
	if command!=-1 and _host():
		next_post-=dt
		if next_post<=0.:_update_wing()
	if not clouds.is_empty():_age_cover(dt)

func _salvo(p:Vector3,late:float)->void:
	var ally=scene.allies
	if not is_instance_valid(ally) or not ally.authority:return
	var wd:Dictionary=ally.defs.howitzer.weapons[0]
	var rng:=RandomNumberGenerator.new()
	rng.seed=hash(Vector2i(roundi(p.x),roundi(p.z)))
	var turn:=rng.randf_range(-PI,PI)
	# One ranging round on the mark, eleven distributed over the circle.
	# Start the incoming part of the arc in the sky, independent of whether
	# the mission spawns a battery. Native collision, damage and FX apply.
	for i in SHOTS:
		var t:=10.+i*.105-late
		if t<=0.:continue
		var r:=SALVO_RADIUS*sqrt(i/float(SHOTS))*rng.randf_range(.87,1.)
		var at:=p+Vector3.RIGHT.rotated(Vector3.UP,turn+i*2.399963)*r
		if not _valid(at):at=p-(at-p)*.5
		if not _valid(at):at=p
		at.y=terrain.ground(at)
		var from:=at+Vector3(200.,1700.,600.)
		var velocity:Vector3=(at-from)/t+Vector3.UP*(4.9*t)
		# -1 is environmental artillery, with no pilot or weapon owner.
		ally._launch(-1,wd._k,from,velocity,t,wd.dmg,wd.splash,-1)

func _cover(at:Vector3,late:float)->void:
	var ch=game.chaff
	if not is_instance_valid(ch):return
	if ch.get_script()!=Cover:return
	cover_node=ch
	var centre:=at+Vector3.UP*90.
	if not ch.al_cloud(centre,true):return
	var cl:Dictionary=ch.clouds.back()
	cl._xb_cover=true
	# Stock age is pinned at full radius. Late peers should join the
	# visual sequence in progress rather than see another detonation.
	cl._xb_visual_age=late
	cl.age=STOCK_CHAFF.GROW_TIME
	clouds.append({"cloud":cl,"at":centre,"left":CLOUD_LIFE-late})

func _age_cover(dt:float)->void:
	if not is_instance_valid(cover_node):
		clouds.clear()
		return
	for i in range(clouds.size()-1,-1,-1):
		var item:Dictionary=clouds[i]
		var cl:Dictionary=item.cloud
		item.left-=dt
		if not cover_node.clouds.has(cl):clouds.remove_at(i)
		elif item.left<=0.00001:
			cover_node.clouds.erase(cl)
			cover_node._release(cl)
			clouds.remove_at(i)
		else:
			# Do not age out, drift or lose opacity before the area's deadline.
			cl.age=STOCK_CHAFF.GROW_TIME
			cl._xb_visual_age=CLOUD_LIFE-item.left
			cl.centre=item.at

func _setup_delivery()->void:
	if not is_instance_valid(scene.get("world_root")):return
	var story=scene.get("story")
	if is_instance_valid(story):
		rs=story.get("rs")
		if is_instance_valid(rs):
			return
	else:
		# Free play has no story clock. Supply only the native service context,
		# without registering a mission or starting any story beats.
		auxiliary=preload("res://scripts/story.gd").new()
		scene.add_child(auxiliary)
		auxiliary.tree_exiting.connect(_unlink_nav,CONNECT_ONE_SHOT)
		auxiliary.set_process(false)
		auxiliary.set_physics_process(false)
		story=auxiliary
		story.m=scene
		story.p=scene.player
		story.swarm=scene.swarm
		story.lasers=scene.lasers
		story.radio=scene.radio
		story.hud=scene.hud
	# d.pos is in map metres. Native containers need the same viewport
	# and moving origin as the terrain. Story only supplies the service.
	rs=Delivery.new()
	scene.world_root.add_child(rs)
	rs.setup(story,scene.mission_data)
	story.rs=rs
	delivery_story=story
	owned_rs=true

func _wing()->Array:
	var result:Array=[]
	for w in game.wing:
		if not is_instance_valid(w) or w==scene.player or not w.has_method("_hold_post"):continue
		if scene.remotes.has(w.slot) or not w.alive or w.hostile or w.phase!="mech":continue
		if w.going_home or w.home_safe or w.story_park or w.scripted or w.rearming or w.flamed_out:continue
		result.append(w)
	return result

func _update_wing()->void:
	next_post=.15
	var leader=scene.player
	var following:=command==FOLLOW
	if following and (not is_instance_valid(leader) or not leader.alive):
		_release_wing()
		return
	var members:=_wing()
	for w in formation.keys():
		if w not in members:_restore_wing(w)
	for i in members.size():
		var w=members[i]
		if not formation.has(w):
			var old:Dictionary={}
			for key in ["story_post","story_hover","story_settle","order_mode","order_lead","slot_offset"]:
				old[key]=w.get(key)
			formation[w]=old
		var offset:Vector3=DIAMOND[i%3]+Vector3.BACK*float(130*(i/3))
		var point:=destination
		if following:
			w.order_lead=leader
			w.order_mode="follow"
			w.slot_offset=offset
			point=leader.pos+offset.rotated(Vector3.UP,leader.yaw)
		else:
			w.order_lead=formation[w].order_lead
			w.order_mode=formation[w].order_mode
			w.slot_offset=formation[w].slot_offset
			if members.size()>1:point+=Vector3.RIGHT.rotated(Vector3.UP,TAU*i/members.size())*38.
		if not _valid(point):point=leader.pos if following else destination
		point.y=terrain.ground(point)
		w.story_post=point
		w.story_settle=true
		w.story_hover=maxf(0.,leader.pos.y-terrain.ground(leader.pos)) if following else 0.

func _restore_wing(w)->void:
	if is_instance_valid(w):
		for key in formation[w]:w.set(key,formation[w][key])
	formation.erase(w)

func _release_wing()->void:
	for w in formation.keys():_restore_wing(w)
	command=-1

# Story's constructor registers its navigator in FlightNav.all as well as
# linking it to the lead. Free play never runs the story navigation reset.
# Remove only our instance; the mission may still own other navigators.
func _unlink_nav()->void:
	if not is_instance_valid(auxiliary):return
	var nav=auxiliary.get("nav")
	if not is_instance_valid(nav):return
	var registry=nav.get_script().get("all")
	if registry is Array:registry.erase(nav)
	var lead=auxiliary.get("lead")
	if is_instance_valid(lead) and lead.nav==nav:lead.nav=null
	if nav.lead==lead:nav.lead=null

func _release_delivery()->void:
	if owned_rs and is_instance_valid(rs):
		if is_instance_valid(delivery_story) and delivery_story.get("rs")==rs:delivery_story.rs=null
		rs.queue_free()
	if is_instance_valid(auxiliary):
		_unlink_nav()
		auxiliary.queue_free()
	auxiliary=null
	delivery_story=null
	rs=null
	owned_rs=false

func dispose()->void:
	_release_wing()
	_age_cover(CLOUD_LIFE+1.)
	_release_delivery()
	scene=null
