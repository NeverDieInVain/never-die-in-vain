extends RefCounted
## A wave is a scheduled check, including checks with no vacancies. The first
## check is deployment itself. Living units never get deleted to free a slot.
const MIXES = {"mixed":"Mixed herd","light":"Warriors and Tanks","armoured":"Destroyer-heavy","tank":"Tank-class only"}
const MAX_LASERS = 16
const MAX_FORTS = 4
const FORT_BODIES = 4  # carcasses in sight kept lying there
const ACTIVE_BUDGET = 200


static func configure_budget(b):
	# The live limit includes distant mass. This separate limit controls
	# native break-offs at the front, allowing for Destroyers' extra slots,
	# the always-active laser sites and individually simulated Fort-class.
	var specialists = 0
	for g in b.groups.values():
		if g.kind=="herd":
			var ramp = g.spec.get("ramp",{})
			specialists += int(g.spec.get("lasers",0))+int(ramp.get("lasers",0))+int(ramp.get("forts",0))
	var sw = b.swarm
	sw.max_active = mini(sw.max_active,maxi(Swarm.HUMAN_RESERVE+1,ACTIVE_BUDGET-Swarm.D_ACTIVE_EXTRA-specialists))
	sw.custom_pilot_slot = 0


## THE LIVE AI CAP as a plan will fly it (configure_budget's number, list item 42): how many BETA think one by one at once
## (Destroyer-class may go D_ACTIVE_EXTRA over it); HUMAN_RESERVE of them only for BETA within HUMAN_CLOSE_R of a pilot.
static func think_cap(plan) -> int:
	var specialists = 0
	for g in plan.get("groups",{}).values():
		if g is Dictionary and g.get("unit","")=="beta_mixed":
			var ramp = g.get("ramp",{})
			specialists += int(g.get("lasers",0))+int(ramp.get("lasers",0))+int(ramp.get("forts",0))
	return mini(Swarm.MAX_ACTIVE,maxi(Swarm.HUMAN_RESERVE+1,ACTIVE_BUDGET-Swarm.D_ACTIVE_EXTRA-specialists))


## Herds close enough to wake together (list item 42: moistbobo's herds pinned "active AI" at the cap): 2+ herds there from
## the start (no reserve, no arrival time), each within WAKE_LINK m of another, more BETA than think_cap. "" or one line.
## point: Callable(mark) -> Vector2 (Document.point: a group's "at" may be a catalogue mark).
const WAKE_LINK = 1500.0
static func crowd_warning(plan, point: Callable) -> String:
	var herds = []
	for id in plan.get("groups",{}):
		var g = plan.groups[id]
		if g is Dictionary and g.get("unit","")=="beta_mixed" and not g.get("reserve",false) and int(g.get("arrival_s",0))<=0:
			herds.append({"id":id,"at":point.call(g.at),"n":int(g.get("count",0))})  # (its Laser-class are within the count)
	var cap = think_cap(plan)
	for c in clusters(herds,WAKE_LINK):
		var n = 0
		for h in c:
			n += int(h.n)
		if c.size()>1 and n>cap:
			return "%s (%d BETA) are close enough to wake together. Only %d think at once, %d of them kept for BETA near a pilot; the rest wait in the mass. Spread them %d m or more apart, or bring some in later (an arrival time or a reserve)." % [
				", ".join(c.map(func(h): return h.id)),n,cap,Swarm.HUMAN_RESERVE,int(WAKE_LINK)]
	return ""


## [{"at": Vector2, ...}] grouped: each item within link m of another in its group (a chain, not a circle).
static func clusters(items: Array, link: float) -> Array:
	var out = []
	var seen = {}
	for i in items.size():
		if seen.has(i):
			continue
		var c = [items[i]]
		seen[i] = true
		var k = 0
		while k < c.size():
			for j in items.size():
				if not seen.has(j) and Vector2(c[k].at).distance_to(Vector2(items[j].at))<=link:
					seen[j] = true
					c.append(items[j])
			k += 1
		out.append(c)
	return out


# Count native AI slots each physics step. Sample the larger formation
# lists once per simulated second and again when the result is final.
static func measure(b):
	var stats=b.swarm_stats
	var forts=0
	for g in b.groups.values():
		if g.has("forts"):
			forts+=alive_forts(g)
	var busy=b.swarm._active.size()+forts
	stats.peak_active=maxi(stats.peak_active,busy)
	if (b.tick-1)%b.hz!=0 and b.status=="running":
		return
	var live=forts
	var mass=0
	for g in b.groups.values():
		if g.kind!="herd" or not g.active:
			continue
		for c in g.members:
			if Swarm.balive(c):
				live+=1
				if not Swarm.bdet(c) and Swarm.bkind(c)!="laser":
					mass+=1
	stats.active=busy
	stats.mass=mass
	stats.alive=live
	stats.peak_alive=maxi(stats.peak_alive,live)
	stats.peak_mass=maxi(stats.peak_mass,mass)


static func validate(r,id,g):
	if not g.has("ramp"):
		return true
	var w = g.ramp
	if not g.has("repeat_s") or g.unit!="beta_mixed":
		return r.fail(id+" needs Endless BETA waves before it can ramp up.")
	if not r.fields(w,["max_alive","add","every"],["mix","lasers","laser_from","forts","fort_from"],id+" ramp"):
		return false
	if not r.whole(w.max_alive,g.count,10000) or not r.whole(w.add,0,10000) or not r.whole(w.every,1,86400):
		return r.fail(id+" needs a live limit at least as high as Units, a non-negative increase and a positive wave interval.")
	if not w.get("mix","mixed") is String or not MIXES.has(w.get("mix","mixed")):
		return r.fail(id+" has an unknown BETA mix.")
	if not r.whole(w.get("lasers",0),0,MAX_LASERS) or not r.whole(w.get("forts",0),0,MAX_FORTS) or not r.whole(w.get("laser_from",4),2) or not r.whole(w.get("fort_from",8),2):
		return r.fail(id+" needs 0–16 Laser-class, 0–4 Fort-class and first waves of 2 or later.")
	if w.get("lasers",0)+w.get("forts",0)>w.max_alive:
		return r.fail(id+" needs room for its combined special units within Max alive.")
	return true


static func target(g,number):
	var w = g.get("ramp",{})
	return mini(int(w.get("max_alive",g.count)),int(g.count)+floori(float(number-1)/w.get("every",1))*int(w.get("add",0)))


static func pool(g):
	var w = g.get("ramp",{})
	return int(w.get("max_alive",g.count))+int(w.get("lasers",0))


static func opening(plan):
	var n = 0
	for g in plan.groups.values():
		if g.unit=="beta_mixed":
			n+=int(g.count)
	return n


static func mix(n,kind):
	var destroyers = n/25
	var grapplers = n/6
	var warriors = n/5
	if kind=="light" or kind=="tank":
		destroyers=0
		grapplers=0
		warriors=n/2 if kind=="light" else 0
	elif kind=="armoured":
		destroyers=n/4
		warriors=n/10
	var out={}
	for pair in [["destroyer",destroyers],["grappler",grapplers],["warrior",warriors],["tank",n-destroyers-grapplers-warriors]]:
		out[pair[0]]=(pair[1]+0.01)/maxi(n,1)
	return out


# FortClass normally looks for the campaign wing. Custom battles own their
# PilotMechs directly, including the pilots still flown by the AI.
class MissionFort extends FortClass:
	func _ai_pilot_model(p: PilotMech) -> MechModel:
		if p.slot == m.director.owner_slot:
			return null
		return m.director.seats[p.slot].model

	func _prey() -> Array:
		var out = []
		for seat in m.director.seats.values():
			if _can_take(seat.pilot):
				out.append(seat.pilot)
		return out


static func configure(g,formations,base):
	var w=g.spec.ramp
	if w.get("lasers",0)>0:
		# A separate stationary formation lets survivors keep their firing
		# position, while the ordinary replacements restart the march.
		g.site=formations.size()
		var site=base.duplicate(true)
		site.erase("column")
		site.count=0
		site.mix={}
		site.nest=g.site
		site.lasers=int(w.lasers)
		site.laser_spread=base.rx
		formations.append(site)


static func prepare_sites(b):
	for g in b.groups.values():
		if g.has("site"):
			for c in b.swarm.blobs[g.site].creatures:
				Swarm.set_balive(c,false)
				b.swarm._bury(c)


static func start(b,g):
	g.forts=[]
	g.laser_members=[]
	g.laser_deployed=0
	g.fort_deployed=0
	# Reserve unused IDs without creating a kill event, gore or bodies.
	# Shuffle first because the engine allocates ordinary members by kind.
	var reserve=g.members.duplicate()
	reserve.shuffle()
	reserve.resize(reserve.size()-int(g.spec.count))
	if g.has("site"):
		g.laser_members=b.swarm.blobs[g.site].creatures
		g.members=g.members+g.laser_members
	for c in reserve:
		Swarm.set_balive(c,false)
		b.swarm._bury(c)


static func alive_forts(g):
	var n=0
	for f in g.get("forts",[]):
		if is_instance_valid(f) and not f.dead:
			n+=1
	return n


static func alive_lasers(g):
	var n=0
	for c in g.laser_members:
		if Swarm.balive(c):
			n+=1
	return n


static func vacancies(b,g):
	var room=int(b.plan.get("beta_cap",10000))
	for other in b.groups.values():
		if other.kind!="herd":
			continue
		var live=b.count(other) if other.active else 0
		# Do not spend a delayed, reserve or fixed-refill herd's slots.
		if not other.active or (other.spec.has("repeat_s") and not other.spec.has("ramp")):
			live=int(other.spec.count)
		room-=live
	return maxi(0,mini(room,target(g.spec,g.wave_no)-b.count(g)))


static func _fort(b,g,index):
	var yaw=-deg_to_rad(g.spec.heading_deg)
	var side=Vector3.RIGHT.rotated(Vector3.UP,yaw)
	var p=b.mark(g.spec.at)+side*(index-0.5*(int(g.spec.ramp.forts)-1))*95.0
	p.x=clampf(p.x,-15999,15999)
	p.z=clampf(p.z,-15999,15999)
	p.y=Terrain.height(p.x,p.z)
	var f=MissionFort.new(b.main,p,yaw)
	f.net_id=g.nest*MAX_FORTS+index
	f.hunt_r=450.0
	f.marching=true
	b.main.world_root.add_child(f)
	f.set_process(false)
	f.set_meta("wave_slot",index)
	f.set_meta("route_i",0)
	f.set_meta("wait_tick",-1)
	g.forts.append(f)


static func march(b,g,dt):
	for f in g.forts:
		if f.dead:
			f._process(dt)
			continue
		var i=int(f.get_meta("route_i"))
		var o=g.queue[i] if i<g.queue.size() else {"do":"hold"}
		f.goal=Vector3.INF
		if o.do=="advance":
			f.goal=b.mark(o.to)
			if b.flat(f.pos).distance_to(f.goal)<24:
				f.set_meta("route_i",i+1)
		elif o.do=="wait":
			if f.get_meta("wait_tick")==-1:
				f.set_meta("wait_tick",b.tick+int(o.seconds)*b.hz)
			if b.tick>=f.get_meta("wait_tick"):
				f.set_meta("route_i",i+1)
				f.set_meta("wait_tick",-1)
		f._process(dt)


# Custom seats are PilotMechs, not Wingmen. Use the normal LaserNet burn
# ceiling, masking, charge and recharge without relying on a human cockpit.
static func exposure(b,s,dt):
	var p=s.pilot
	var net=b.main.lasers
	if not p.alive or p.phase!="mech" or net.mute or net.sites.is_empty() or p.agl<=2.0:
		s.exposed=0.0
		return
	var top=LaserNet.body_top(p.stance)
	var ceiling=net.feet_burn(p.pos.x,p.pos.z,top)
	var site=-1
	if ceiling[1]>=0 and p.pos.y>ceiling[0]+2.0:
		site=net.shooter_at(p.pos,top,int(ceiling[1]),p.slot)
	if site<0 or not net.site_ready(site):
		s.exposed=0.0
		return
	if s.get("exposed",0.0)==0.0:
		b.last_event=s.id+"    /    Laser lock"
	s.exposed=s.get("exposed",0.0)+dt
	if s.exposed<net.charge_at(site,net.charge_time):
		return
	s.exposed=0.0
	var eye=net.eye_at(site)
	if Game.chaff!=null and Game.chaff.blocks(eye,p.pos+Vector3.UP*5):
		return
	net.beam(eye,p.pos+Vector3.UP*5+p.vel*LaserNet.BEAM_TIME,p)
	s.beam_due=b.tick+ceili(LaserNet.BEAM_TIME*b.hz)
	s.beam_dmg=net.damage_at(site)
	s.beam_from=eye


static func specialists(b,g,room):
	var w=g.spec.ramp
	var added=0
	var view=b.swarm.seen_view()
	if g.wave_no>=int(w.get("fort_from",8)) and w.get("forts",0)>0:
		var occupied=[]
		var bodies=g.forts.filter(func(f): return f.dead).size()
		for f in g.forts.duplicate():
			if f.dead:
				# A carcass in sight stays, up to FORT_BODIES a group (the oldest go first).
				if bodies>FORT_BODIES or not b.swarm.corpse_seen(f.pos,view):
					bodies-=1
					g.forts.erase(f)
					f.queue_free()
			else:
				occupied.append(f.get_meta("wave_slot"))
		for i in int(w.forts):
			if added>=room:
				break
			if i not in occupied:
				_fort(b,g,i)
				g.fort_deployed+=1
				added+=1
	if g.wave_no>=int(w.get("laser_from",4)) and g.has("site") and added<room:
		b.swarm.wake_nest(g.site)
		var site=b.swarm.blobs[g.site]
		for c in g.laser_members:
			if added>=room:
				break
			if not Swarm.balive(c):
				b.swarm.leave_seen(c,view)
				b.swarm._revive_one(c,site)
				site.pinned.erase(c)
				g.laser_deployed+=1
				added+=1
	return added
