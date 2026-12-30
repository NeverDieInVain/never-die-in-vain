class_name ZoneFleet
extends Node3D
## THE FLEET AS SCENERY (2026-11-03, OPERATION: BEACHHEAD on THE HIVE (COAST)): the TSF carrier and the battleships
## standing off a coast for a whole mission, from a "fleet" block (the story's, else the mission's, else the zone's):
##   "fleet": {"carrier": [x, z, heading], "battleships": [[x, z, heading, hull number], ...],
##             "bombard": {"at": [[x, z], ...], "gap": s, "tof": s, "first": s, "stagger": s}}
## heading: degrees, 0 = the bow toward -z (north), 90 = toward +x (east). Every machine builds the same fleet.
## The carrier's deck is GROUND (Terrain.deck, chained onto any deck already there: CarrierDeck below): a TSF stands on
## it, rides its elevators (the platform's height over each shaft) and skims it in NOE. The story's carrier start
## (scripts/carrier_start.gd) launches the flight off it; with no "carrier" in the block, a "carrier_start" places one.
## THE GUNS: the battleships shell the "bombard" points (scripts/bombardment.gd: real shells, the Laser-class may burn
## them; kills on the host only, Swarm.blast_kill) while fire(true): the story cue [t, "fleet_fire", true / false].
## Perf: the ships' own visibility ranges (their full meshes to 1.4-1.6 km, a silhouette LOD beyond, the hangar to
## 700 m); no shadows past the hulls'; the deck floods lit only at dusk / night; nothing runs per frame but the
## ships' small turret / elevator loops (the bombardment idles with no shells up).

static var current: ZoneFleet = null
static var _deck: CarrierDeck = null  # (installed by Story.start_of before the player is placed: the deck holds them up while loading)
## THE ALLIES' PADS: "carriers" entries with a 4th element true ([x, z, heading, true]): their flight decks are ground for
## the Allies (Allies._ground: the A-10 TSAs ride one in close to the strand and lift off it, the Developer 2026-11-07:
## "brought close to the shore via TSF carrier, they can fly over the water in"). Each: the hull's frame, inverted.
static var pads: Array[Transform3D] = []
static var pads_y: PackedFloat32Array = PackedFloat32Array()


## The flight deck's top under (x, z) on an allies' pad, -INF off them (the deck's plain outline: no lifts, no taper).
static func pad_top(x: float, z: float) -> float:
	for i in pads.size():
		var l: Vector3 = pads[i] * Vector3(x, 0.0, z)
		if absf(l.x) < CarrierShip.DECK_W - 4.0 and l.z > CarrierShip.BOW_Z + 20.0 and l.z < CarrierShip.STERN_Z - 6.0:
			return pads_y[i] + CarrierShip.DECK_Y
	return -INF

var carrier: CarrierShip
var ships: Array = []  # Battleship
var bomb: Bombardment
var fx
var far_bomb: Bombardment  # (the far battleships down the coast on the other beaches: "far_bombard")
var others: Array = []  # the other carriers and the escorts (scenery: Node3D)
var damage  # FleetDamage (scripts/fleet_damage.gd): the fleet under the Laser-class's fire, the Heavy Laser-class's ships
var spec := {}
var xf := Transform3D.IDENTITY  # the carrier's frame, ABSOLUTE world (not render space: Game.origin)
var firing := false


## The block for this mission: the story's "fleet", the mission's, the zone's; {} none. A "carrier_start" with no
## fleet carrier still puts the carrier there.
static func block_of(mission: Dictionary) -> Dictionary:
	var s: Dictionary = mission.get("story", {})
	var f = s.get("fleet", mission.get("fleet", Terrain.zone_data.get("fleet", {})))
	var out: Dictionary = (f as Dictionary).duplicate(true) if f is Dictionary else {}
	if not out.has("carrier") and s.get("carrier_start") is Dictionary:
		var cs: Dictionary = s["carrier_start"]
		var at: Array = cs.get("at", [0, 0])
		out["carrier"] = [float(at[0]), float(at[1]), float(cs.get("heading", 0.0))]
	# (the hull: the block's "carrier_model", else the carrier start's "model", else the old five-lift ship)
	if not out.has("carrier_model") and s.get("carrier_start") is Dictionary and (s["carrier_start"] as Dictionary).has("model"):
		out["carrier_model"] = String(s["carrier_start"]["model"])
	return out


## The carrier's frame from a block (absolute world): its origin at the waterline amidships, the bow -Z.
static func carrier_xf(blk: Dictionary) -> Transform3D:
	var c: Array = blk.get("carrier", [0, 0, 0])
	var y := Terrain.sea_level if Terrain.has_sea() else Terrain.height(float(c[0]), float(c[1]))
	return Transform3D(Basis(Vector3.UP, -deg_to_rad(float(c[2]) if c.size() > 2 else 0.0)), Vector3(float(c[0]), y, float(c[1])))


## The deck as ground, now (before anything is built: Story.start_of places the flight on it). Idempotent.
static func install_deck(mission: Dictionary) -> CarrierDeck:
	var blk := block_of(mission)
	if not blk.has("carrier"):
		return null
	var x := carrier_xf(blk)
	if _deck != null and _deck.zone == Terrain.zone and _deck.xf.is_equal_approx(x) and Terrain.deck == _deck \
			and _deck.model == String(blk.get("carrier_model", "tsf_carrier")):
		return _deck
	if _deck != null and Terrain.deck == _deck:
		Terrain.deck = _deck.prev
	_deck = CarrierDeck.new()
	_deck.set_model(String(blk.get("carrier_model", "tsf_carrier")))
	_deck.xf = x
	_deck.inv = x.affine_inverse()
	_deck.zone = Terrain.zone
	_deck.prev = Terrain.deck
	Terrain.deck = _deck
	return _deck


static var _pending: PackedStringArray = []


## Start the fleet's models and textures loading on worker threads (main.gd, early in the load, once the zone is set):
## ensure() then picks them up instead of reading them from disk on the main thread (the Performance Agent 2026-11-21:
## ensure was 1.44 s, mostly the carrier and battleship glbs and their textures). Nothing to do without a fleet.
static func request(mission: Dictionary) -> void:
	_pending.clear()
	var blk := block_of(mission)
	if blk.is_empty() or "--nofleet" in OS.get_cmdline_user_args():
		return
	if DisplayServer.get_name() == "headless":  # (no worker loads on the dummy renderer: Set4Figure.request)
		return
	var paths: Array = []
	if blk.has("carrier"):
		paths.append(CarrierShip.layout_of(String(blk.get("carrier_model", "tsf_carrier")))["glb"])
	if not (blk.get("carriers", []) as Array).is_empty():
		paths.append(CarrierShip.layout_of(String(blk.get("carriers_model", blk.get("carrier_model", "tsf_carrier"))))["glb"])
	if not (blk.get("battleships", []) as Array).is_empty():
		paths.append(Battleship.GLB)
		for f in ["hull", "hangar_floor", "grey", "dark", "deck"]:
			paths.append(Battleship.TEX + f + ".png")
			paths.append(Battleship.TEX + f + "_n.png")
		paths.append_array([Battleship.TEX + "ripple.png", Battleship.TEX + "lights.png", "res://assets/naval/battleship/tex/marks.png"])
	if not (blk.get("escorts", []) as Array).is_empty():
		paths.append("res://assets/naval/destroyer/destroyer.glb")
	for pth in paths:
		var p := String(pth)
		if p in _pending or ResourceLoader.has_cached(p) or not ResourceLoader.exists(p):
			continue
		if ResourceLoader.load_threaded_request(p) == OK:
			_pending.append(p)


## Build the mission's fleet under the world root (once). null when the mission has none.
static func ensure(world_root: Node3D, mission: Dictionary, lights := false) -> ZoneFleet:
	if current != null and is_instance_valid(current):
		return current
	var held := []  # (request()'s worker loads, collected: held while the ships are built from them)
	for p in _pending:
		held.append(ResourceLoader.load_threaded_get(p))
	_pending.clear()
	var blk := block_of(mission)
	if blk.is_empty() or "--nofleet" in OS.get_cmdline_user_args():  # (--nofleet: A/B its cost; the deck start needs it)
		return null
	var f := ZoneFleet.new()
	f.name = "ZoneFleet"
	world_root.add_child(f)
	f._build(blk, mission, lights)
	current = f
	return f


func _exit_tree() -> void:
	if current == self:
		current = null
		pads.clear()
		pads_y.clear()
	if _deck != null and Terrain.deck == _deck:
		Terrain.deck = _deck.prev
	_deck = null


func _build(blk: Dictionary, mission: Dictionary, lights: bool) -> void:
	spec = blk
	pads.clear()
	pads_y.clear()
	if blk.has("carrier"):
		install_deck(mission)
		xf = carrier_xf(blk)
		carrier = CarrierShip.new(String(blk.get("carrier_model", "tsf_carrier")))
		add_child(carrier)
		carrier.transform = xf  # (this node sits at the world root's origin: local = absolute world)
		carrier.lights_on = lights
		Weather.cover_ship = carrier  # (no rain in its hangar)
		if _deck != null:
			_deck.ship = carrier
	for b in blk.get("battleships", []):
		var a: Array = b
		var s := Battleship.new(int(a[3]) if a.size() > 3 else 11 + ships.size())
		add_child(s)
		var y := Terrain.sea_level if Terrain.has_sea() else 0.0
		s.transform = Transform3D(Basis(Vector3.UP, -deg_to_rad(float(a[2]) if a.size() > 2 else 0.0)), Vector3(float(a[0]), y, float(a[1])))
		ships.append(s)
	# THE REST OF THE FLEET (the Developer 2026-11-03: "a good naval presence i.e. multiple tsf carriers for all the TSFs"):
	# "carriers": [[x, z, heading]...] the other TSF carriers (no deck as ground: nobody lands on them here), "escorts":
	# [[x, z, heading, hull number]...] the destroyers (scripts/destroyer.gd). Scenery; their own LODs.
	var sea_y := Terrain.sea_level if Terrain.has_sea() else 0.0
	for c in blk.get("carriers", []):
		var a: Array = c
		# (the other carriers: the block's "carriers_model", else ours: one hull's meshes and textures loaded, not two)
		var cs := CarrierShip.new(String(blk.get("carriers_model", blk.get("carrier_model", "tsf_carrier"))))
		add_child(cs)
		cs.transform = Transform3D(Basis(Vector3.UP, -deg_to_rad(float(a[2]) if a.size() > 2 else 0.0)), Vector3(float(a[0]), sea_y, float(a[1])))
		cs.lights_on = lights
		others.append(cs)
		if a.size() > 3 and bool(a[3]):
			pads.append(cs.transform.affine_inverse())
			pads_y.append(sea_y)
	var dscript = load("res://scripts/destroyer.gd") if ResourceLoader.exists("res://scripts/destroyer.gd") else null
	for e in blk.get("escorts", []):
		if dscript == null:
			break
		var a: Array = e
		var d: Node3D = dscript.new(int(a[3]) if a.size() > 3 else 101 + others.size())
		add_child(d)
		d.transform = Transform3D(Basis(Vector3.UP, -deg_to_rad(float(a[2]) if a.size() > 2 else 0.0)), Vector3(float(a[0]), sea_y, float(a[1])))
		others.append(d)
	# THE GUNS: "bombard" {"ships": [battleship indices] (default all but the "far_bombard"'s), "at", ...}: the near
	# battleships on the story's points (moved on with the push: the cue fleet_aim), checked off our own (_danger);
	# "far_bombard" {"ships", "at"}: the far ones on the other beaches down the coast (Bombardment.far: flashes only).
	var bd: Dictionary = blk.get("bombard", {})
	var fb: Dictionary = blk.get("far_bombard", {})
	var far_ships: Array = []
	for k in fb.get("ships", []):
		if int(k) < ships.size():
			far_ships.append(ships[int(k)])
	var near_ships: Array = []
	if bd.has("ships"):
		for k in bd["ships"]:
			if int(k) < ships.size():
				near_ships.append(ships[int(k)])
	else:
		near_ships = ships.filter(func(x): return not far_ships.has(x))
	if not near_ships.is_empty() and not (bd.get("at", []) as Array).is_empty():
		fx = preload("res://scripts/defence_fx.gd").new()
		fx.flash_fog_free = true
		add_child(fx)
		bomb = Bombardment.new()
		add_child(bomb)
		bomb.setup(near_ships, fx, {"gap": float(bd.get("gap", 9.0)), "first": float(bd.get("first", 3.0)),
			"stagger": float(bd.get("stagger", 1.4)), "tof": float(bd.get("tof", 8.0)), "seed": int(bd.get("seed", 46))})
		bomb.aim_points = _pts(bd["at"])
		bomb.light_k = 0.45 if lights else 1.0
		bomb.danger = _danger
	if not far_ships.is_empty() and not (fb.get("at", []) as Array).is_empty():
		if fx == null:
			fx = preload("res://scripts/defence_fx.gd").new()
			fx.flash_fog_free = true
			add_child(fx)
		far_bomb = Bombardment.new()
		far_bomb.far = true
		add_child(far_bomb)
		far_bomb.setup(far_ships, fx, {"gap": float(fb.get("gap", 16.0)), "first": float(fb.get("first", 6.0)),
			"stagger": float(fb.get("stagger", 5.0)), "tof": float(fb.get("tof", 10.0)), "seed": int(fb.get("seed", 47))})
		far_bomb.aim_points = _pts(fb["at"])
		far_bomb.light_k = 0.45 if lights else 1.0
		far_bomb.start()  # (the other beaches' war: on from the start, the whole mission)
	# THE FLEET UNDER FIRE ("damage": {"protect": "carrier" (default: our carrier never crippled), "far_lasers", "seed"}):
	# every ship in one list, in this build order (the same on every machine): our carrier, the battleships, the rest.
	var dm = blk.get("damage")
	if dm is Dictionary:
		damage = preload("res://scripts/fleet_damage.gd").new()
		damage.name = "FleetDamage"
		add_child(damage)
		if carrier != null:
			damage.add_ship(carrier, "carrier", true)
		for b in ships:
			damage.add_ship(b, "battleship", false)
		for o in others:
			damage.add_ship(o, "carrier" if o is CarrierShip else "escort", false)
		damage.setup(self, dm)
	LogBatch.out("FLEET built: carrier %s, %d battleships, %d other ships, bombard %d points, far %d points%s" % [
		"at %.0f,%.0f" % [xf.origin.x, xf.origin.z] if carrier != null else "none", ships.size(), others.size(),
		bomb.aim_points.size() if bomb != null else 0, far_bomb.aim_points.size() if far_bomb != null else 0, ", under fire" if damage != null else ""])


static func _pts(arr: Array) -> Array:
	var out: Array = []
	for q in arr:
		out.append(Vector3(float(q[0]), Terrain.height(float(q[0]), float(q[1])), float(q[1])))
	return out


## Check fire (Bombardment.danger): a 46 cm shell's point within DANGER_R of one of ours (the flight, the landing force).
const DANGER_R := 700.0  # (was 380: the Developer 2026-11-04, "the ships need to stop firing near the TSFs")
const DANGER_LEAD := 8.0  # s: where each machine will be when the shell lands (its flight time), as well as where it is


func _danger(p: Vector3) -> bool:
	var r2 := DANGER_R * DANGER_R
	var who: Array = Game.wing.duplicate()
	who.append(Game.player)
	for w in who:
		if w != null and is_instance_valid(w) and w.get("alive"):
			if Vector2(w.pos.x - p.x, w.pos.z - p.z).length_squared() < r2:
				return true
			var v = w.get("vel")
			if v is Vector3:
				var ahead: Vector3 = w.pos + (v as Vector3) * DANGER_LEAD
				if Vector2(ahead.x - p.x, ahead.z - p.z).length_squared() < r2:
					return true
	var al = Game.allies
	if al != null:
		for u in al.vehicles:
			if u != null and u.alive and Vector2(u.pos.x - p.x, u.pos.z - p.z).length_squared() < r2 * 0.5:
				return true
	return false


## The story cue [t, "fleet_fire", on]: the battleships shell the bombard points (on) or cease fire (off; the shells
## already up still land). Harmless with no fleet or no guns.
static func fire(on: bool) -> void:
	var f := current
	if f == null or not is_instance_valid(f) or f.bomb == null:
		return
	if on and not f.firing:
		f.bomb.start()
	f.bomb.running = on
	f.firing = on
	LogBatch.out("FLEET guns %s" % ("open fire" if on else "cease fire"))


## The story cue [t, "fleet_aim", [[x, z], ...]]: the near battleships' guns lifted onto new points (the push moving
## inland: the plain ahead of the beachhead, the apron, the gate's approaches). Every machine.
static func aim(points: Array) -> void:
	var f := current
	if f == null or not is_instance_valid(f) or f.bomb == null or points.is_empty():
		return
	f.bomb.aim_points = _pts(points)
	f.spec["bombard_at"] = points
	LogBatch.out("FLEET guns laid on %d new points (%.0f, %.0f ...)" % [points.size(), float(points[0][0]), float(points[0][1])])


## The near battleships' points, no log line (THE SEAWALL's: every few seconds on the BETA's biggest masses, SeawallSite._fleet_aim_tick).
static func aim_quiet(points: Array) -> void:
	var f := current
	if f == null or not is_instance_valid(f) or f.bomb == null or points.is_empty():
		return
	f.bomb.aim_points = _pts(points)


## The story cue [t, "fleet_forts", [x, z], r, share]: a share of the near battleships' salvos on the live Fort-class within r m
## of there, wherever they've walked to (r 0: off). Bombardment.fort_r.
static func aim_forts(at: Array, r: float, share: float) -> void:
	var f := current
	if f == null or not is_instance_valid(f) or f.bomb == null:
		return
	f.bomb.fort_c = Vector3(float(at[0]), 0.0, float(at[1])) if at.size() > 1 else Vector3.ZERO
	f.bomb.fort_r = r
	f.bomb.fort_share = share
	LogBatch.out("FLEET guns %s" % ("on the Fort-class within %.0f m of (%.0f, %.0f), %.0f%% of salvos" % [r, f.bomb.fort_c.x, f.bomb.fort_c.z, share * 100.0] if r > 0.0 else "off the Fort-class"))


## Ship-frame point -> absolute world.
func to_world(local: Vector3) -> Vector3:
	return xf * local


func ship_yaw() -> float:
	return xf.basis.get_euler().y


## THE CARRIER'S DECK as ground (Terrain.deck): its top over the deck's outline (the platform's height over each
## elevator shaft: up or down, it moves), -INF off it (or the deck it was chained onto, a SeawallSite).
## A walkable hangar (the 10-lift's "walk", 2026-11-05): a body whose feet are under the deck (y) stands on the hangar's
## floor, and in a shaft on the platform only when it's at or under its feet (risen over you: the pit's floor). The walls
## and the ceiling are CarrierStart's (the free start's _hangar_clamp); the deck's height everywhere else, as before.
class CarrierDeck:
	extends RefCounted
	var xf := Transform3D.IDENTITY
	var inv := Transform3D.IDENTITY
	var zone := ""
	var prev = null  # the deck there before (top_at), or null
	var ship: CarrierShip = null
	var model := "tsf_carrier"
	var lifts: Array = CarrierShip.LAYOUTS["tsf_carrier"]["lifts"]
	var walk := false
	var hangar := [0.0, 0.0, 0.0]  # [half width, z0, z1]

	func set_model(m: String) -> void:
		var lay := CarrierShip.layout_of(m)
		model = m if CarrierShip.LAYOUTS.has(m) else "tsf_carrier"
		lifts = lay["lifts"]
		walk = bool(lay.get("walk", false))
		hangar = lay.get("hangar", [0.0, 0.0, 0.0])

	func top_at(x: float, z: float, y := INF) -> float:
		var under: float = prev.top_at(x, z, y) if prev != null else -INF
		if zone != Terrain.zone:
			return under
		var l := inv * Vector3(x, xf.origin.y, z)
		if l.z < CarrierShip.BOW_Z or l.z > CarrierShip.STERN_Z:
			return under
		var hw := CarrierShip.DECK_W
		if l.z < CarrierShip.DECK_TAPER_Z:  # (the bow's taper)
			hw = lerpf(CarrierShip.DECK_BOW_HW, CarrierShip.DECK_W, (l.z - CarrierShip.BOW_Z) / (CarrierShip.DECK_TAPER_Z - CarrierShip.BOW_Z))
		elif l.z > CarrierShip.DECK_STERN_CH_Z:  # (the stern's chamfered corners)
			hw = lerpf(CarrierShip.DECK_W, CarrierShip.DECK_STERN_HW, (l.z - CarrierShip.DECK_STERN_CH_Z) / (CarrierShip.STERN_Z - CarrierShip.DECK_STERN_CH_Z))
		if absf(l.x) > hw:
			return under
		var top := CarrierShip.DECK_Y
		var feet := y - xf.origin.y  # (INF: no body, the highest floor)
		var shaft := false
		for e in lifts.size():
			var c: Vector2 = lifts[e]
			if absf(l.x - c.x) < CarrierShip.ELEV_HALF and absf(l.z - c.y) < CarrierShip.ELEV_HALF:
				var k := ship.elevator_k(e) if ship != null and is_instance_valid(ship) and ship.is_node_ready() else 0.0
				top = lerpf(CarrierShip.HANGAR_Y, CarrierShip.DECK_Y, k)
				if walk and feet < top - 1.5:
					top = CarrierShip.HANGAR_Y  # (under the platform: it rose over you)
				shaft = true
				break
		if walk and not shaft and feet < CarrierShip.DECK_Y - 2.5 and absf(l.x) < float(hangar[0]) + 2.0 \
				and l.z > float(hangar[1]) - 2.0 and l.z < float(hangar[2]) + 2.0:
			top = CarrierShip.HANGAR_Y  # (in the hangar, under the deck)
		elif not walk and not shaft and feet < CarrierShip.HANGAR_Y + 3.0 and absf(l.x) < 4.0 \
				and l.z > float(CarrierShip.ELEV_Z[0]) and l.z < float(CarrierShip.ELEV_Z[4]) + CarrierShip.BAY_DZ + 4.0:
			top = CarrierShip.HANGAR_Y  # (waiting in a bay for its lift: CarrierStart holds it there, but the other PCs were sent it up on the deck, before that; a player 2026-12-27, NDIV-8J)
		return maxf(xf.origin.y + top, under)
