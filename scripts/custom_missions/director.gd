extends RefCounted
## Mission clock, commands and stable pilot identities. Only the sortie may tick
## the owned machine. AI uses the same PilotMech, gun magazines and projectiles.
const Ops = preload("res://scripts/custom_missions/operations.gd")
const Waves = Ops.Waves
var fired = {}
var released = {}
var stage = ""
var stage_mark
var cp
var supply
var live_orders = 0
var entered = 0
var has_finish = false
const HERD_SPEED = 36.0
var plan: Dictionary
var locations: Dictionary
var groups = {}
var seats = {}
var owner_slot = 0
var request = -1
var awaiting_neutral = false
var last_event = ""
var tick = 0
var status = "running"
var results = {}
var swarm_stats = {"alive":0,"active":0,"mass":0,"peak_alive":0,"peak_mass":0,"peak_active":0,"target_active":Waves.ACTIVE_BUDGET}
var swarm: Swarm
var army: Allies
var view
var running = false
var paused = false
var main
var hz = Engine.physics_ticks_per_second


func prepare(host, config: Dictionary) -> Array:
	main = host
	plan = config.plan
	has_finish = plan.get("events",[]).any(func(e): return e.action=="win")
	locations = config.catalogue.locations
	seed(int(plan.seed))
	var formations = []
	var flight_index = 0
	var order = plan.groups.keys()
	# Keep the native pilot in slot 1 even if the plan lists other flights first.
	if main.player_group:
		order.erase(main.player_group)
		order.push_front(main.player_group)
	for id in order:
		var spec = plan.groups[id]
		var group = {"id": id, "spec": spec, "members": [], "active": false,
			"at": mark(spec.at), "queue": [], "index": -1, "until": 0, "order": "pending",
			"kind": config.catalogue.units[spec.unit]["class"], "army": -1, "nest": -1}
		if group.kind == "tsf":
			group.flight_index = flight_index
			flight_index += 1
		group.queue = _route(spec)
		groups[id] = group
		if group.kind == "herd":
			group.nest = formations.size()
			var base = _formation(group)
			formations.append(base)
			if spec.has("ramp"):
				Waves.configure(group,formations,base)
	return formations


func _route(spec):
	var route = []
	for order in spec.orders:
		for leg in order.get("via", []):
			route.append({"do": order.do, "to": leg})
		route.append(order)
	return route


func start():
	cp = Ops.CP.new(main.radio)
	army = main.allies
	swarm = main.swarm
	Waves.configure_budget(self)
	Waves.prepare_sites(self)
	_arrivals()
	if main.player_group:
		owner_slot = 1
		swarm.custom_pilot_slot = 1
		awaiting_neutral = true
	view = preload("res://scripts/custom_missions/observer.gd").new()
	main.add_child(view)
	view.setup(self)
	if owner_slot:
		main.start_flight(seats[owner_slot])
	else:
		main.watch()
	if plan.has("supply"):
		supply = preload("res://scripts/custom_missions/supply.gd").new()
		main.add_child(supply)
		supply.configure(self)
	running = true


func mark(id) -> Vector3:
	var xz = id if id is Array else locations[id].m
	return Vector3(xz[0], 0, xz[1])


func flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)


func _formation(g: Dictionary) -> Dictionary:
	var s = g.spec
	var n = int(s.get("ramp",{}).get("max_alive",s.count)) - int(s.get("lasers",0))
	var mix = Waves.mix(n,s.get("ramp",{}).get("mix","mixed"))
	var half = maxf(s.width_m * 0.5, 1.0) / Swarm.FORM_SPREAD
	var face = Vector3.FORWARD.rotated(Vector3.UP, -deg_to_rad(s.heading_deg))
	var f = {"wx": g.at.x, "z": g.at.z, "rx": half,
		"rz": half * (0.32 if s.formation == "front" else 1.0), "count": n,
		"mix": mix, "drift": 0, "face": [face.x, face.z], "nest": g.nest, "asleep": true}
	if s.get("lasers",0)>0:
		f.lasers = int(s.lasers)
		f.laser_spread = half
	if s.formation == "column":
		f.column = [g.at.x + face.x * 100, g.at.z + face.z * 100, maxf(80, s.width_m * 2)]
	return f


func _arrivals():
	for g in groups.values():
		var s = g.spec
		if g.active or (s.get("reserve",false) and not released.has(g.id)) or tick < int(s.get("arrival_s", 0)) * hz:
			continue
		g.active = true
		match g.kind:
			"herd":
				swarm.wake_nest(g.nest)
				g.blob = swarm.blobs[g.nest]
				g.members = g.blob.creatures
				if s.has("repeat_s"):
					g.next_wave = tick + int(s.repeat_s)*hz
					g.wave_no = 1
					g.strength = int(s.count)
					if s.has("ramp"):
						Waves.start(self,g)
					g.waves = 1
					g.deployed = int(s.count)
			"tsf":
				for i in int(s.count):
					_spawn_seat(g, i)
			_:
				g.army = army.spawn_group({"name": g.id, "type": s.unit,
					"at": [g.at.x, g.at.z], "count": int(s.count), "face": -s.heading_deg,
					"formation": s.formation, "spacing": s.spacing_m})
				g.members = army.groups[g.army].units
				if s.has("slots") or s.formation in ["diamond","echelon"]:
					for i in g.members.size():
						var u = g.members[i]
						u.pos = g.at + _offset(s,i)
						u.pos.y = Terrain.height(u.pos.x,u.pos.z)
						u.dest = u.pos
		_next(g)


func _wave(g):
	# Schedule from actual deployment, including reserves. A full herd skips
	# this interval. Reuse dead creature IDs, never allocate a second herd.
	g.next_wave = tick + int(g.spec.repeat_s)*hz
	g.wave_no += 1
	var missing = Waves.vacancies(self,g) if g.spec.has("ramp") else int(g.spec.count)-count(g)
	if missing <= 0:
		return
	var added = Waves.specialists(self,g,missing) if g.spec.has("ramp") else 0
	if added<missing:
		added += _reinforce(g,missing-added)
	if added<=0:
		return
	g.waves += 1
	g.deployed += added
	g.strength = count(g)
	last_event = "%s   /   Wave %d   +%d BETA" % [g.id.to_upper(),g.wave_no,added]


func _reinforce(g,missing):
	# Only the advancing formation moves. The laser battery holds its ground.
	var origin = mark(g.spec.at)
	if flat(g.blob.pos).distance_to(origin)>0.7:
		# story_loose actually promotes a survivor. Preflight the entire
		# formation before touching it. A packed front waits for another check.
		var free = swarm.max_active - swarm._active.size()
		var pending = []
		for member in g.blob.creatures:
			if Swarm.balive(member) and not Swarm.bdet(member):
				if pending.size()>=free:
					g.deferred_refills = g.get("deferred_refills",0)+1
					return 0
				pending.append(member)
		for member in pending:
			if not swarm.story_loose(member):
				return 0
	swarm.move_formation(g.blob,origin)
	var added = swarm.story_revive_n(g.blob,missing,origin,0.0,true)
	if added>0:
		g.at = origin
		g.queue = _route(g.spec)
		g.index = -1
		_next(g)
	return added


func _offset(s: Dictionary, i: int) -> Vector3:
	var v = Ops.offset(s,i)
	return Vector3(v.x,0,v.y)


func _spawn_seat(g: Dictionary, i: int):
	var slot = seats.size() + 1
	var s = main.machine(g, i, slot)
	var p = s.pilot
	p.slot = slot
	p.pos = g.at + _offset(g.spec, i)
	p.pos.y = Terrain.ground_top(p.pos.x, p.pos.z)
	p.prev_pos = p.pos
	p.ground_h = p.pos.y
	p.yaw = -deg_to_rad(g.spec.heading_deg)
	p.yaw_target = p.yaw
	p.prev_basis = p.basis()
	p.input_enabled = false
	p.invuln = false
	p.auto = {}
	p.vel = Vector3.ZERO
	p.grounded = true
	s.model.position = p.pos
	s.model.basis = p.basis()
	s.model.visible = true
	g.members.append(p)
	s.merge({"group": g.id, "id": "%s-%02d" % [g.id, i + 1], "offset": _offset(g.spec, i),
		"target": {}, "aim": p.pos + p.flat_forward() * 500, "shots": 0, "cool": 0.0})
	if s.profile.get("pilot","").strip_edges()!="":
		s.id = s.profile.pilot
	seats[slot] = s


func redirect(id,verb,where = null,live = false):
	var g = groups[id]
	var order = {"do":verb}
	if where != null:
		order.to = where
	g.queue = [order]
	g.index = -1
	if g.active:
		if verb=="hold":
			g.at = flat(view.center(g))
			if g.army>=0:
				army.order(g.army,"hold")
				for u in g.members:
					u.dest = u.pos
		_next(g)
	if live:
		live_orders += 1
		cp.say("hold" if verb=="hold" else "route")
		last_event = id.to_upper()+"    /    "+verb.to_upper()


func _next(g: Dictionary):
	g.index += 1
	var o = g.queue[g.index] if g.index < g.queue.size() else {"do": "hold"}
	g.order = o.do
	if g.kind == "herd":
		g.blob.vel = Vector3.ZERO
	if g.order == "wait":
		g.until = tick + int(o.seconds) * hz
	if o.has("to"):
		g.at = mark(o.to)
		if g.army >= 0:
			army.order(g.army, "go", [g.at.x, g.at.z])
			for i in g.members.size():
				g.members[i].dest = g.at + _offset(g.spec, i)


func _orders(g: Dictionary):
	if g.order == "wait" and tick >= g.until:
		_next(g)
	if g.order in ["hold", "wait"]:
		return
	if g.kind == "herd":
		var at = g.at if swarm._spire == null else flat(swarm._spire.stand(g.blob, g.at))  # (at a Hive's spire: the nearest it comes)
		var d = at - flat(g.blob.pos)
		if d.length() > 0.7:
			# Swarm normally cuts drift to a quarter at first contact, even
			# several km away. Advance is an explicit march to the marker.
			var scale = Swarm.ENGAGED_ADVANCE if g.blob.engaged else 1.0
			g.blob.vel = d.normalized() * HERD_SPEED / scale
			return
	else:
		# An independent player cannot strand the rest of a flight at a turn.
		# A lone pilot still owns their route until they reach it or hand back.
		var ignore_player = g.kind == "tsf" and owner_slot != 0 and count(g) > 1
		for u in g.members:
			if not u.alive or (ignore_player and u.slot == owner_slot):
				continue
			var goal = g.at + seats[u.slot].offset if g.kind == "tsf" else u.dest
			if flat(u.pos).distance_to(goal) > (35 if g.kind == "tsf" else 12):
				return
	_next(g)


func hit(slot: int, part: String, amount: float, kind: String):
	if not army.on_swarm_hit(slot, part, amount, kind) and seats.has(slot):
		var p = seats[slot].pilot
		if kind == "grappler_pounce_on":
			return
		if kind == "grappler_pounce":
			amount = Swarm.G_POUNCE_PIN_DMG
		if kind.begins_with("destroyer"):
			p.destroyer_impact(kind, part, amount)
		else:
			p.take_damage(part if p.parts.has(part) else "torso", Swarm.grapple_blow(part, amount), kind)


func latch(slot: int, count: int):
	if not army.on_swarm_latched(slot, count) and seats.has(slot):
		seats[slot].pilot.latched = count
		if seats[slot].model:
			seats[slot].model.set_clingers(count, swarm.latched_parts(slot), swarm.latched_seeds(slot))


func eligible(slot: int) -> bool:
	if not seats.has(slot) or status != "running":
		return false
	var s = seats[slot]
	return s.group in plan.start.takeover and s.pilot.alive and s.pilot.phase == "mech" and not s.pilot.locked_out


# Commit at a physics boundary, before either controller supplies this tick's inputs.
# A request names a particular slot, never the next survivor in a changing roster.
func _handoff():
	if owner_slot and not eligible(owner_slot):
		request = 0
	if request < 0:
		return
	var slot = request
	request = -1
	if slot and (owner_slot or not eligible(slot)):
		last_event = "Seat unavailable"
		return
	if owner_slot:
		var old = seats[owner_slot]
		old.pilot.input_enabled = false
		last_event = old.id + ("   /   AI resumed" if old.pilot.alive else "   /   Lost")
	owner_slot = slot
	swarm.custom_pilot_slot = slot
	awaiting_neutral = slot != 0
	if slot:
		entered += 1
		main.take(seats[slot])
		last_event = seats[slot].id + "   /   You have control"
	else:
		main.watch()
	view.switched(slot)


func _controls_ready() -> bool:
	for action in ["fwd", "back", "left", "right", "boost", "jump", "descend", "dodge",
			"fire_l", "fire_r", "sword", "eject", "self_destruct", "grip", "chaff", "reload", "stance"]:
		if Input.is_action_pressed(action):
			return false
	return true


func _target_pos(c: Dictionary) -> Vector3:
	var pos = Swarm.bpos(c)
	if not Swarm.bdet(c):
		pos = swarm.blobs[Swarm.bblob(c)].pos + Swarm.boff(c)
		pos.y = Terrain.height(pos.x, pos.z)
	return pos + Vector3.UP * float(Swarm.KINDS[Swarm.bkind(c)].h) * 0.48


func _scan(p: PilotMech) -> Dictionary:
	var best = {}
	var distance = 1150.0 * 1150.0
	for b in swarm.blobs:
		if b.asleep:
			continue
		# A distant formation's members are all outside weapons range. Its
		# detached fighters can still be close to us, so keep testing those.
		var reach = 1150.0 + b.er
		var far = flat(b.pos-p.pos).length_squared() > reach*reach
		var candidates = b.pinned if far else b.creatures
		for c in candidates:
			if not Swarm.balive(c) or Swarm.blatched(c):
				continue
			var v = Swarm.bpos(c) if Swarm.bdet(c) else b.pos + Swarm.boff(c)
			var d = v.distance_squared_to(p.pos)
			if d < distance:
				best = c
				distance = d
	return best


func _gun(s: Dictionary, shoot: bool, dt: float):
	var p = s.pilot
	var w = s.weapons
	w._tick_reloads(dt)
	s.cool = maxf(s.cool - dt, 0.0)
	for g in w.guns.arms + w.guns.pintles:
		g.cool = maxf(0, g.cool - dt)
	if s.profile.get("policy")=="silent" or not shoot or s.cool > 0 or p.downed or p.pinned or w.safe.arms:
		return
	for n in 2:
		var hand = (s.shots + n) % 2
		var g = w.guns.arms[hand]
		if w.hand_gun_out(hand) or not w.gun_ok("arms", hand) or w.melee_hand(hand) or g.get("melee", false) or g.left <= 0 or g.cool > 0 or g.get("reload", 0) > 0:
			continue
		var muzzle = p.pos + Vector3.UP * 11.0 + p.basis().x * (3 if hand else -3)
		var dir = (s.aim - muzzle).normalized()
		var scatter = {"rookie":2.2,"regular":1.0,"veteran":0.6}[s.profile.get("skill","regular")]
		dir = Weapons._spread_dir(dir, float(g.get("spread", 0.004))*scatter)
		var speed = w.hand_speed()
		w._spawn(muzzle, Weapons.launch(dir, p.vel, speed), g.dmg, g.get("splash", 0.0), g.cal, false,
			p.slot, Weapons.TINT_WING, 2.2, g.get("pen", 0.0), g.get("slug", false))
		s.model.fire_rifle(hand)
		var eye = Game.player.pos if owner_slot else view.camera.position
		Game.sfx.play(g.get("sound", "rifle"), -7.0, 0.06, muzzle.distance_to(eye), 1.0, 160)
		g.left -= 1
		g.cool = 1.0 / g.rate
		s.shots += 1
		s.cool = maxf(0.06, g.cool * 0.5)
		return


func _fly(s: Dictionary, dt: float):
	var p = s.pilot
	if not p.alive or p.phase != "mech":
		p.step(dt)
		return
	var shoot = false
	if (tick + p.slot * 3) % 12 == 0:
		s.target = _scan(p)
	var d = groups[s.group].at + s.offset - flat(p.pos)
	var way = d
	if not s.target.is_empty() and Swarm.balive(s.target):
		s.aim = _target_pos(s.target)
		var to_target = flat(s.aim - p.pos)
		if d.length() < 35:
			way = to_target
		shoot = p.flat_forward().dot(to_target.normalized()) > 0.73 and (s.profile.get("policy")!="guard" or to_target.length()<450)
	else:
		s.aim = p.pos + p.flat_forward() * 500 + Vector3.UP * 11
		var reach = 450.0 if s.profile.get("policy")=="guard" else 1150.0
		for fort in FortClass.all:
			if fort.dead or not fort.awake or fort.pos.distance_to(p.pos)>=reach:
				continue
			reach = fort.pos.distance_to(p.pos)
			s.aim = fort.knee_at((tick/60+p.slot)%8)
			var bearing = flat(s.aim-p.pos)
			if d.length()<35:
				way=bearing
			shoot=p.flat_forward().dot(bearing.normalized())>0.73
	if d.length()>35:
		var steer = d.normalized()
		for other in groups[s.group].members:
			if other!=p and other.alive:
				var gap = flat(p.pos-other.pos)
				if gap.length()<24:
					steer += gap.normalized()*(24-gap.length())*0.06
		if tick%6==p.slot%6:
			var probe = p.pos + steer*clampf(p.vel.length()*0.45,15,55)
			s.avoid = Game.props.collide(probe,6.0,16.0)
		if s.get("avoid",Vector3.ZERO)!=Vector3.ZERO:
			var side = steer.cross(Vector3.UP)
			steer += side*(1.6 if side.dot(s.avoid)>=0 else -1.6)
		way = steer*100
	var turn = wrapf(atan2(-way.x, -way.z) - p.yaw, -PI, PI) if way.length() > 6 else 0.0
	p.auto = {"turn": turn, "w": clampf((d.length() - 6) / 60, 0, 1) if absf(turn) < 1 and d.length() > 15 else 0.0,
		"noe": d.length() > 300 and absf(turn) < 0.55, "dodge": false}
	p.step(dt)
	var correction = Game.props.collide(p.pos, 3.0, 16.0)
	if correction != Vector3.ZERO:
		p.pos += correction
		p.vel = p.vel.slide(correction.normalized())
	if p.alive:
		_gun(s, shoot, dt)


func before_step(dt: float):
	_arrivals()
	_handoff()
	if awaiting_neutral and _controls_ready():
		awaiting_neutral = false
		Game.player.input_enabled = true
	for g in groups.values():
		if g.active:
			if g.has("next_wave") and tick>=g.next_wave:
				_wave(g)
			_orders(g)
			if g.has("forts"):
				Waves.march(self,g,dt)
	if not owner_slot and not swarm.lasers.is_empty():
		main.lasers.now+=dt
		main.lasers._place()
	var active_sword = Game.sword
	Game.sword = null
	for s in seats.values():
		if s.has("beam_due") and tick>=s.beam_due:
			s.erase("beam_due")
			if float(s.get("beam_dmg",LaserNet.KILL_DMG))<LaserNet.KILL_DMG:
				LaserNet.scorch(s.pilot,s.beam_from,s.beam_dmg)  # (a mod's weaker beam)
			else:
				s.pilot.kill("LASER-CLASS")
		if s.pilot.slot != owner_slot:
			if not swarm.lasers.is_empty() and not s.has("beam_due"):
				Waves.exposure(self,s,dt)
			_fly(s, dt)
			s.weapons._move_tracers(dt)
			s.weapons._ghost_tick(dt)
		elif s.has("exposed"):
			s.exposed=0.0
	Game.sword = active_sword


func after_step():
	if owner_slot and not eligible(owner_slot):
		_handoff()
	tick += 1
	for o in plan.objectives:
		if results.has(o.id):
			continue
		if count(groups[o.group]) < o.min_alive:
			results[o.id] = "failed"
			status = "failed"
		elif tick >= int(o.seconds) * hz:
			results[o.id] = "passed"
	if status=="failed":
		cp.say("failure",true)
	else:
		Ops.step(self)
	if status=="running" and not has_finish and results.size()>0 and results.size()==plan.objectives.size():
		status = "passed"
		cp.say("success",true)
	if supply and status=="running":
		supply.step(self,1.0/hz)
	Waves.measure(self)
	if status != "running" and view:
		if owner_slot:
			_handoff()
		view.end_battle()


func count(g: Dictionary) -> int:
	var n = Waves.alive_forts(g) if g.has("forts") else 0
	for u in g.members:
		if Swarm.balive(u) if g.kind == "herd" else (u.alive and (g.kind != "tsf" or u.phase == "mech")):
			n += 1
	return n


func statistics():
	var ally=0
	var enemy=0
	var lost=0
	var destroyed=0
	for g in groups.values():
		if not g.active:
			continue
		var n=count(g)
		if g.kind=="herd":
			var deployed = int(g.get("deployed",g.spec.count))
			enemy+=deployed
			destroyed+=deployed-n
		else:
			ally+=int(g.spec.count)
			lost+=int(g.spec.count)-n
	var summary="%d s    /    Allies lost %d of %d    •    BETA destroyed %d of %d" % [tick/hz,lost,ally,destroyed,enemy]
	return {"summary":summary,"ratio":float(lost)/maxi(1,ally),"enemies":enemy}


func finish():
	if not running:
		return
	if view.trial and Game.has_meta("builder_return"):
		var report=statistics()
		var factor=0.8 if status=="failed" or report.ratio>0.7 else (1.2 if status=="passed" and report.ratio<0.25 else 1.0)
		if not report.enemies:
			factor=1.0
		report.factor=factor
		report.summary=status.to_upper()+"    /    "+report.summary+"\n"+("Keep current strength" if factor==1.0 else ("Try 20% fewer BETA" if factor<1 else "Try 20% more BETA"))+"   •   Single-run estimate"
		var restore=Game.get_meta("builder_return")
		restore.result=report
		Game.set_meta("builder_return",restore)
	running = false
	main.return_to_menu()
