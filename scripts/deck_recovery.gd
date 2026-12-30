class_name DeckRecovery
extends Node
## THE DECK LANDING (2026-11-03, the Developer: "finish the mission"): the flight comes home to the TSF carrier
## (ZoneFleet's) and sets down on it; the elevators take each machine down into the hangar, then the debrief.
##
##   [t, "deck_recover"]           (story cue) start it: every elevator comes up flush with the deck, each machine's
##                                 own elevator is its landing spot (slot n: elevator n, as THE DECK START), the
##                                 story's "home" point becomes your elevator (the HUD's marker, the lead's "to"), and
##                                 the lead's route comes round to approach from astern (one route authority: the
##                                 story's _set_lead; the turn's points ROUND_* in the ship's frame, wide for its pace).
##   "until": {"on_deck": true}    the player's machine is down in the hangar (or the player's out of it: dead, ejected),
##                                 or Backspace skipped it (with the wind-down).
## THE CATCH: once a machine is within CATCH_R of the ship and under CATCH_H over the deck, in any mode, at any speed, the
## deck crew take it: the machine is flown on a smooth curve from where it is, how it's moving, to a hover over its
## elevator, faces the course, settles onto the platform (the jolt), the units off; a beat later the platform goes down.
## It never fails on a technicality: no speed or angle gate, no wave-off. The player's HUD says when and where.
## The AI (the host's) are caught the same way as they come over the ship behind the lead. Remote humans' elevators
## go down on this machine when theirs has landed on it (their own machine flies them).
## Backspace (DeckRecovery.skip via main._skip_to_debrief): every local machine straight down into the hangar.

const CATCH_R := 650.0  # m from the ship's centre (flat)
const CATCH_H := 140.0  # m over the deck
const APPROACH_V := 55.0  # m/s the curve's pace (its time: the distance / this, APPROACH_MIN..MAX s)
const APPROACH_MIN := 4.0
const APPROACH_MAX := 14.0
const HOVER_H := 12.0  # m over the platform at the curve's end
const SETTLE := 2.2  # s down onto the platform
const PARK := 1.2  # s on the deck before the platform goes down
const LOWER := 6.0  # s the deck to the hangar
const DONE_AFTER := 1.5  # s in the hangar before on_deck()
## The approach from astern (ship frame: x starboard, z aft; metres): out past the port side, round the stern, in.
const ROUND := [Vector3(-1000, 0, -200), Vector3(-900, 0, 1300), Vector3(0, 0, 1700)]
const BRING_R := 3000.0  # m: the player caught, the AI this close are brought in with them (the flight lands together)
const FINAL_V := 90.0  # m/s the lead's pace round the stern and on the final (clear air, landing: MISSION_RULES 2.3)

var s  # Story
var m
var p: PilotMech
var fleet: ZoneFleet
var ship: CarrierShip
var bodies := {}  # key (slot) -> {"w": Wingman or null (the player) or RemotePilot ("remote"), "e", "phase", "t", ...}
var clock := 0.0
var _done_t := -1.0
var _skipped := false
var _log := "--carrier-log" in OS.get_cmdline_user_args()
var _toast_t := 0.0


func setup(story, p_fleet: ZoneFleet) -> void:
	live = self
	s = story
	m = story.m
	p = story.p
	fleet = p_fleet
	ship = fleet.carrier
	name = "DeckRecovery"
	for e in ship.lifts.size():
		ship.move_elevator(e, true, 4.0, 0.8)  # (every platform up flush: the landing spots)
	_add(null, Net.my_slot)
	for w in Game.wing:
		if OrbitalDivers.owns(int(w.slot)):
			continue  # (THE ORBITAL DIVERS stay ashore)
		if w is Wingman and w.alive and "--deck-noai" not in OS.get_cmdline_user_args():
			_add(w, int(w.slot))
		elif w is RemotePilot and int(w.slot) >= 1 and int(w.slot) != Net.my_slot:
			_add(w, int(w.slot), true)
	# Your elevator is "home" now (the HUD's marker, the lead's "to"); the lead's route comes round to the stern.
	var mine := _spot(_lift(Net.my_slot))
	s.points["home"] = mine
	var via: Array = []
	for q: Vector3 in ROUND:
		var w := fleet.to_world(q)
		via.append([w.x, w.z])
	if s.lead.pos.distance_to(fleet.xf.origin) > CATCH_R * 1.5:
		s._set_lead({"mode": "plan", "to": [mine.x, mine.z], "via": _via_ahead(via), "speed": FINAL_V, "agl": 14.0, "end": "through"})
	if m.hud.prompt_text == "":
		m.hud.prompt_text = KeyBinds.short("skip_debrief") + ": SKIP TO THE DEBRIEF"
	m.hud.toast("DECK: ELEVATOR %d - APPROACH FROM ASTERN, LOW AND SLOW" % (_lift(Net.my_slot) + 1), 5.0)
	LogBatch.out("DECK RECOVERY: %d machines, the player on elevator %d" % [bodies.size(), _lift(Net.my_slot) + 1])


## The round-the-stern points still ahead of the lead (one it's already past, or beside, is dropped: MISSION_RULES 1.2).
func _via_ahead(via: Array) -> Array:
	var lp: Vector3 = fleet.xf.affine_inverse() * s.lead.pos
	var out: Array = []
	for i in via.size():
		var q: Vector3 = ROUND[i]
		if lp.z > q.z - 200.0 and i < via.size() - 1:
			continue  # (she's already further aft than this point: on to the next)
		out.append(via[i])
	return out


func _add(w, slot: int, remote := false) -> void:
	bodies[slot] = {"w": w, "slot": slot, "e": _lift(slot), "phase": "remote" if remote else "inbound", "t": 0.0,
		"puppet0": w.puppet if w is Wingman else null, "last": Vector3.INF}


## Elevator e's platform top, flush with the deck (world).
func _spot(e: int) -> Vector3:
	var c: Vector2 = ship.lifts[e]
	return fleet.to_world(Vector3(c.x, CarrierShip.DECK_Y, c.y))


## Slot n's elevator on this hull (CarrierShip.slot_lift: the 10-lift's free ones for any slot it doesn't place).
func _lift(slot: int) -> int:
	var e := CarrierShip.slot_lift(ship.model, slot)
	return e if e >= 0 else ship.lifts.size() - 1


## The story's until "on_deck": the player's machine is down in the hangar (or the player's out of it), or skipped.
func on_deck() -> bool:
	if _skipped:
		return true
	if not p.alive or p.phase != "mech":
		return _guests_down()
	return _done_t >= 0.0 and clock - _done_t >= DONE_AFTER and _guests_down()


## The other humans' machines are down too (docs/MP_AUDIT.md 2: the landing ended on the host's alone, a guest still on its
## approach). Each says so when its own is in the hangar ("deck"); one dead, out of its machine or gone isn't waited for, and
## nobody is past GUEST_WAIT s after the host's own.
const GUEST_WAIT := 90.0
var _guest_down := {}
func guest_down(slot: int) -> void:
	_guest_down[slot] = true
	LogBatch.out("DECK RECOVERY slot %d (a guest) is down in the hangar at %.1f s" % [slot, clock])


func _guests_down() -> bool:
	if not Net.online() or (_done_t >= 0.0 and clock - _done_t > GUEST_WAIT):
		return true
	for k in bodies:
		var b: Dictionary = bodies[k]
		if String(b["phase"]) != "remote" or _guest_down.has(int(k)) or not Net.is_human(int(k)):
			continue
		var w = b["w"]
		if is_instance_valid(w) and w.alive and String(w.get("phase")) == "mech":
			return false
	return true


## Backspace: every local machine straight down into the hangar.
func skip() -> void:
	_skipped = true
	for k in bodies:
		var b: Dictionary = bodies[k]
		if String(b["phase"]) in ["remote", "hangar"] or b.get("gone", false):
			continue
		_catch(b)
		b["pos"] = _spot(int(b["e"]))
		_go(b, "hangar")
		ship.set_elevator(int(b["e"]), 0.0)
		_pose(b, _hangar_pos(b), 0.0, true)
	LogBatch.out("DECK RECOVERY skipped at %.1f s" % clock)


## THE CATCH's machines aren't bumped (TsfBodies): the crew flies each one onto its own elevator, the curves cross, and the
## shove knocked them into each other (the Developer 2026-11-04: "a TSF hit me during the auto landing"). The live one or none.
static var live: DeckRecovery = null


## Is this machine (a Wingman, or null: the player) being brought in by the crew now (caught, not inbound or down below)?
func caught(w) -> bool:
	for k in bodies:
		var b: Dictionary = bodies[k]
		if b["w"] == w and not String(b["phase"]) in ["inbound", "remote"] and not b.get("gone", false):
			return true
	return false


func drives(w) -> bool:
	var b: Dictionary = bodies.get(int(w.slot), {})
	return not b.is_empty() and b["w"] == w and not String(b["phase"]) in ["inbound", "remote"] and not b.get("gone", false)


func drive(_w, _dt: float) -> void:
	pass  # (posed in _physics_process, after main's step)


func _go(b: Dictionary, ph: String) -> void:
	if _log:
		LogBatch.out("DECK RECOVERY t %6.2f  %s (slot %d, elevator %d) -> %s" % [clock, _who(b), int(b["slot"]), int(b["e"]) + 1, ph])
	b["phase"] = ph
	b["t"] = 0.0


func _who(b: Dictionary) -> String:
	return "ME" if b["w"] == null else String(b["w"].callsign)


func _body_pos(b: Dictionary) -> Vector3:
	return p.pos if b["w"] == null else (b["w"].pos as Vector3)


func _body_vel(b: Dictionary) -> Vector3:
	return p.vel if b["w"] == null else (b["w"].vel as Vector3)


func _body_yaw(b: Dictionary) -> float:
	return p.yaw if b["w"] == null else float(b["w"].yaw)


func _alive(b: Dictionary) -> bool:
	if b["w"] == null:
		return p.alive and p.phase == "mech"
	return is_instance_valid(b["w"]) and bool(b["w"].alive) and String(b["w"].phase) == "mech"


func _physics_process(dt: float) -> void:
	if ship == null:
		return
	clock += dt
	var deck_y := fleet.xf.origin.y + CarrierShip.DECK_Y
	for key in bodies:
		var b: Dictionary = bodies[key]
		if b.get("gone", false):
			continue
		if not _alive(b):
			b["gone"] = true
			if b["w"] is Wingman and b["w"].puppet == self:
				b["w"].puppet = b["puppet0"]
			continue
		b["t"] = float(b["t"]) + dt
		var t: float = b["t"]
		var e: int = b["e"]
		match String(b["phase"]):
			"remote":
				# (another human, flown by their own machine: their platform goes down here once they're standing on it)
				var rp: Vector3 = _body_pos(b)
				var l: Vector3 = fleet.xf.affine_inverse() * rp
				var on := absf(l.x - float(ship.lifts[e].x)) < CarrierShip.ELEV_HALF and absf(l.z - float(ship.lifts[e].y)) < CarrierShip.ELEV_HALF and absf(rp.y - deck_y) < 2.0
				b["on_t"] = float(b.get("on_t", 0.0)) + dt if on else 0.0
				if float(b["on_t"]) > PARK:
					ship.move_elevator(e, false, LOWER, 0.4)
					b["gone"] = true
			"inbound":
				var bp := _body_pos(b)
				var flat := Vector2(bp.x - fleet.xf.origin.x, bp.z - fleet.xf.origin.z).length()
				if flat < CATCH_R and bp.y - deck_y < CATCH_H:
					_catch(b)
					if b["w"] == null:
						for k2 in bodies:
							var o: Dictionary = bodies[k2]
							if o["w"] is Wingman and String(o["phase"]) == "inbound" and not o.get("gone", false) 									and Vector2(o["w"].pos.x - fleet.xf.origin.x, o["w"].pos.z - fleet.xf.origin.z).length() < BRING_R:
								_catch(o)
				elif b["w"] == null and clock - _toast_t > 6.0 and flat < CATCH_R * 3.0:
					_toast_t = clock
					m.hud.toast("DECK: WITHIN %.0f m, UNDER %.0f m - HOLD FOR RECOVERY" % [CATCH_R, CATCH_H], 3.0)
			"approach":
				var T: float = b["T"]
				var k := clampf(t / T, 0.0, 1.0)
				var p0: Vector3 = b["p0"]
				var v0: Vector3 = b["v0"]
				var p1 := _spot(e) + Vector3(0, HOVER_H, 0)
				var h00 := 2.0 * k * k * k - 3.0 * k * k + 1.0
				var h10 := k * k * k - 2.0 * k * k + k
				var h01 := -2.0 * k * k * k + 3.0 * k * k
				var at := p0 * h00 + v0 * (T * h10) + p1 * h01
				at.y = maxf(at.y, Terrain.ground_surface(at) + 4.0)  # (never into the sea, the deck's edge or the island)
				var yaw := lerp_angle(float(b["yaw0"]), fleet.ship_yaw(), smoothstep(0.35, 1.0, k))
				_pose(b, at, yaw, false, dt)
				if k >= 1.0:
					_go(b, "settle")
			"settle":
				var k := clampf(t / SETTLE, 0.0, 1.0)
				var at := _spot(e) + Vector3(0, HOVER_H * (1.0 - k * k * (3.0 - 2.0 * k)), 0)
				_pose(b, at, fleet.ship_yaw(), false, dt)
				if k >= 1.0:
					_touch(b)
					_go(b, "park")
			"park":
				_pose(b, _spot(e), fleet.ship_yaw(), true, dt)
				if t >= PARK:
					ship.move_elevator(e, false, LOWER, 0.4)
					_go(b, "lower")
			"lower":
				_pose(b, fleet.to_world(ship.elevator_top(e)), fleet.ship_yaw(), true, dt)
				if ship.elevator_k(e) <= 0.001 and not ship.elevator_moving(e):
					_go(b, "hangar")
					if b["w"] == null and _done_t < 0.0:
						_down()
			"hangar":
				_pose(b, _hangar_pos(b), fleet.ship_yaw(), true, dt)
				if b["w"] == null and _done_t < 0.0:
					_down()


## The player's machine is down in the hangar, flown in or skipped there: a guest tells the host, who waits for it (_guests_down).
## (A guest who skipped never said so: with the host dead nothing else ended the beat but its long time limit, everyone stuck on
## the carrier. Players 2026-12-27 / 29, NDIV-8S, NDIV-9F.)
func _down() -> void:
	_done_t = clock
	LogBatch.out("DECK RECOVERY the player's down in the hangar at %.1f s%s" % [clock, " (skipped)" if _skipped else ""])
	if Net.online() and not Net.is_host():
		Net.send_sortie_ev("deck", {})


func _hangar_pos(b: Dictionary) -> Vector3:
	var c: Vector2 = ship.lifts[int(b["e"])]
	return fleet.to_world(Vector3(c.x, CarrierShip.HANGAR_Y, c.y))


## The deck crew have it: the curve from where it is, how it's moving, to the hover over its elevator.
func _catch(b: Dictionary) -> void:
	var bp := _body_pos(b)
	var to := _spot(int(b["e"])) + Vector3(0, HOVER_H, 0)
	var v := _body_vel(b)
	b["p0"] = bp
	b["v0"] = v.limit_length(90.0)
	# (a steady slow-down from its speed to the hover: about twice the distance over the speed; the curve's swing
	# out past the line is then a third of the way at most, never a loop out to sea)
	b["T"] = clampf(2.0 * bp.distance_to(to) / maxf(Vector2(v.x, v.z).length(), APPROACH_V), APPROACH_MIN, APPROACH_MAX)
	b["yaw0"] = _body_yaw(b)
	b["last"] = Vector3.INF
	if b["w"] == null:
		if m.formation != null:
			m.formation.allowed = false  # (no formation lock from here on: the deck crew fly you in)
			m.formation.release("deck")
		m.hud.toast("DECK: SECURED ON ELEVATOR %d" % (int(b["e"]) + 1), 3.0)
		if m.cockpit != null:
			m.cockpit.gesture("form")
	else:
		var wm: Wingman = b["w"]
		if wm.puppet != self:
			b["puppet0"] = wm.puppet
		wm.puppet = self
		wm.story_park = false
	_go(b, "approach")


## Down on the platform: the jolt, the units off, on its feet.
func _touch(b: Dictionary) -> void:
	ship.pad_blast(-1 - int(b["e"]), true)
	get_tree().create_timer(0.8, false).timeout.connect(ship.pad_blast.bind(-1 - int(b["e"]), false))
	if b["w"] == null:
		if p.noe:
			p.set_noe(false)
		p.set_hover(false)
		p.jolt.emit(0.45)
		if m.cockpit != null:
			m.cockpit.gesture("order")  # (the master off: the units spooling down)


## The pose this step (the player's after main's step: the camera rides it).
func _pose(b: Dictionary, world: Vector3, yaw: float, feet: bool, dt := 0.0) -> void:
	var last: Vector3 = b["last"]
	var vel := (world - last) / dt if last != Vector3.INF and dt > 0.0 else Vector3.ZERO
	b["last"] = world
	var w = b["w"]
	if w == null:
		p.input_enabled = false
		p.pos = world
		p.yaw = yaw
		p.yaw_target = yaw
		p.vel = Vector3.ZERO if feet else vel  # (on the platform: the lift's motion isn't the machine's speed)
		p.grounded = feet
		p.agl = 0.0 if feet else world.y - Terrain.ground_surface(world)
		return
	var wm: Wingman = w
	wm.pos = world
	wm.vel = vel
	wm.yaw = yaw
	wm.agl = 0.0 if feet else world.y - Terrain.ground_surface(world)
	wm.noe = String(b["phase"]) == "approach"
	wm.position = world
	wm.rotation = Vector3(0, yaw, 0)
	var mo: MechModel = wm.model
	if mo == null:
		return
	mo.grounded = feet
	if feet:
		mo.throttle = 0.0
		mo.thrust_dir = Vector3.ZERO
		mo.stance = 0.0
	else:
		var hv := Vector2(vel.x, vel.z).length()
		mo.throttle = clampf(0.45 + hv / 160.0, 0.0, 1.0)
		mo.stance = move_toward(mo.stance, 1.0 if hv > 30.0 else 0.0, dt * 0.9)
		var local := Basis(Vector3.UP, yaw).inverse() * vel
		mo.thrust_dir = mo.thrust_dir.lerp(Vector3(local.x / 40.0, 0.4 + vel.y / 20.0, local.z / 40.0).limit_length(1.0), minf(dt * 3.0, 1.0))
