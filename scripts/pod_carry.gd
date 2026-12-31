class_name PodCarry
extends RefCounted
## THE POD CARRY (the Developer 2026-11-08: "AI also needs rules for trying to rescue downed team mates as a priority,
## covering fire, maybe grabbing an ejected pod by freeing a hand up etc"; canon, docs/cockpit_access_eject_rescue.md
## 2c C0: allied TSFs carry off a pilot's whole Control Unit). ONE shared mechanic, the AI wing's and the player's:
##   - FREE A HAND (an AI with a gun in both hands drops that hand's gun: it falls and is gone for the mission; with one gun
##     or none, as here): the carrying hand's gun goes on the hip (MechModel.holster_hand; the player's own H + click, or a
##     hand already empty). That hand can't fire while it carries; the other hand and the pintles still can.
##   - GRAB: a landed pod (its pilot still inside) within GRAB_R m of the carrier's hand, the carrier low (GRAB_AGL)
##     and slow (GRAB_V): the hand closes on the block. The player: the empty hand's grab (HandGrab: hold LMB / RMB)
##     reaches for a pod first, if one's in reach; or I held by the pod (PodPickup: the hand freed as the AI's is).
##   - CARRY: the pod rides in that hand (its pilot's position: the net state carries it to the other screens as it
##     always has, nothing new on the wire). No HAF while carrying.
##   - SET DOWN: at a SAFE POINT (safe_at: a custom mission's POD DROP POINT, the carrier's home (where its flight started:
##     the FARP, the pad; on a carrier mission a spot on the carrier's deck), the mission's ride home, well behind THE
##     SEAWALL, or by a friendly vehicle out of the fight; never on the water, never by the BETA), the pod is put down and
##     its pilot is SAVED:
##     out of the fight, alive, ejected (ONE FATE PER PILOT: ejected or killed, never both). Only delivered counts as saved.
##   - SET DOWN WHERE YOU WANT (set_down: the player's I held): on the ground there (never the sea); saved only at a safe point.
##   - DROPPED: the carrier knocked down, pinned, out of its machine or dead: the pod falls where it is, and its pilot is
##     back on their own (sat in the pod, then on foot), as before the grab.
## The pod's pilot waits in the pod for a pickup (Wingman._update_out) while the flight can still come for them, rather
## than climbing straight out into the herd on foot.
## THE PLAYER'S OWN POD (the Developer 2026-11-09: "do so the AI can grab my pod and save me"): the same mechanic, the same
## scored decision and swoop. The pod's owner here is the PilotMech; what's particular to the seat (the hatch, the siege,
## the jolts, PodFeed) is LastResort's: pod_grabbable, pod_taken, pod_dropped, pod_set_down. Set down, the pilot is alive
## and ejected as a pod that was never touched: the debrief says EJECTED. Your own, solo: the sortie ends there
## (StorySortie._pod_home_tick); else the mission goes on to its own end.
## CO-OP (NET_PROTOCOL 92; the Developer 2026-11-09: "finish for coop"): the host decides everything (`carried`, tick). A
## guest's pod is a RemotePilot on the host, grabbed like any other; a guest's own grab asks the host ("podg"). Each change
## is one reliable "podc" to everyone (`held`, by slot), and every screen then works the pod's place out from the carrier
## it already sees: nothing new per frame. The guest's own game moves its pod from the hand (PilotMech._pod_step), and
## the net state sends that on as it always has.
## A PILOT ON FOOT (the Developer 2026-12-31, on a player's "a way to evacuate pilots on foot"): the same carry. Out of a lost
## machine and on their own (Distress.out_on_foot; never one who got out by choice), the hand takes them as it takes a pod: they
## sit on the palm (MechModel.rider_xform), nothing on the ground can get at them, and set down at a safe point they're saved.
## Dropped, they're thrown clear and winded, as off a knocked-out tank (GroundRide). `phase` stays "foot" throughout.
## Tests: --podnet=<mode> (scripts/pod_net_test.gd); where a pod is taken: --podnet=drop_audit / drop_run (scripts/pod_drop_test.gd).
## Log: PODCARRY lines. Tests: the debug scene wing_pod_grab (and _open), WingWatch's PODLEFT.

const GRAB_R := 16.0  # m from the hand to the block
const GRAB_AGL := 14.0  # m: the carrier at most this high
const GRAB_V := 45.0  # m/s: and at most this fast (a swoop, not a strafing run)
const DELIVER_R := 160.0  # m
const HAND_AT := Vector3(-4.6, 6.8, -3.2)  # the carrying hand's palm, the left hand's, in the machine's frame (x mirrored: the right)
const POD_WAIT_RESCUE := 60.0  # s a pod's pilot sits tight for a pickup while the flight can still come
const SAFE_CLEAR := 300.0  # m: no BETA up and about this near, for a spot behind THE SEAWALL or by a friendly vehicle to be safe
const AUTO_CLEAR := 1000.0  # m: and no formation this near, awake or not, where a carrier lets go of it by itself short of a named place
const WALL_DEEP := 400.0  # m behind THE SEAWALL a carrier lets go of it by itself (by hand: anywhere past its land face)
const WALL_FAR := 3000.0  # m from the wall: past the fight at it (a home across the water: the mountain hangar)
const RETHINK_S := 3.0  # s between looks at whether where it's going is still safe
const LATE_S := 200.0  # s with it in hand: from then on anywhere dry, this side of the wall and clear of the BETA will do
const SHIP_HOME_R := 1500.0  # m: a home this near the carrier (the deck it started on, the sortie's RTB by the ship) is its deck
const DECK_SPOT := Vector3(-24.0, 0.0, 28.0)  # the carrier's deck spot a pod's taken to (ship frame: port side, between two lifts, off the island)
const EDGE := 12500.0  # m: a spot picked on the map stays this near its middle
const DECK_R := 15.0  # m: a deck home is reached this near its spot (not the deck's edge or an open lift's shaft: the hangar floor)

static var carried := {}  # (host) carrier instance id -> [carrier, pod owner (Wingman, the player, a guest's RemotePilot), hand, owner's slot]
static var held := {}  # (every machine, from "podc") pod owner's slot -> [carrier's slot, hand]
static var _hstart := {}  # (host) a human pilot's slot -> where they started: where they deliver
const S_TAKEN := 0  # "podc" stages
const S_DROP := 1
const S_SAFE := 2
const S_GONE := 3
static var home := {}  # carrier instance id -> where it delivers (the player's: where it started)
static var points: Array[Vector3] = []  # a custom mission's POD DROP POINTS (its "pod_points": placements.gd)
static var _since := {}  # carrier instance id -> when it took the pod (s of mission time)
static var _look := {}  # carrier instance id -> the next look at where it's going
static var saved := 0  # (tests) pods delivered this mission
static var dropped := 0  # (tests) pods dropped
static var grabs := 0  # (tests)
static var put_downs := 0  # (tests) pods set down away from home (set_down)
static var _main = null
static var _off := "--pod-carry=off" in OS.get_cmdline_user_args()  # (tests: no pod carry, the old behaviour)
static var _test := _test_arg()


static func _test_arg() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--podnet="):
			return a.substr(9)
	return ""


static func reset(main) -> void:
	_main = main
	carried = {}
	held = {}
	_hstart = {}
	home = {}
	points = []
	_since = {}
	_look = {}
	for d in main.mission_data.get("pod_points", []):
		if d is Dictionary and d.get("at") is Array and (d["at"] as Array).size() >= 2:
			var q := Vector3(float(d["at"][0]), 0.0, float(d["at"][1]))
			if q.is_finite():
				q.y = Terrain.height(q.x, q.z)
				points.append(q)
	if not points.is_empty():
		LogBatch.out("PODCARRY pod drop points: %s" % ", ".join(points.map(func(q): return "(%.0f, %.0f)%s" % [q.x, q.z, "" if _dry(q) else " IN THE SEA: not used"])))
	saved = 0
	dropped = 0
	grabs = 0
	put_downs = 0


static func enabled() -> bool:
	return not _off


## A landed pod with its pilot still in it, or a pilot on foot, nobody carrying them, not yet saved.
static func grabbable(o) -> bool:
	if _off or o == null or not is_instance_valid(o):
		return false
	var lr = _seat(o)
	if o.phase == "foot":
		return Distress.out_on_foot(o) and o.get("scooter") == null and (lr == null or lr.foot_grabbable()) and (_main == null or _main.training == null)
	if lr != null:
		return lr.pod_grabbable()
	if o is RemotePilot:  # (a guest's on the host, or anyone's on a guest's game: from what the net state says)
		return o.alive and o.phase == "pod" and o.agl < EjectPod.REST_H + 0.5 and absf(o.vel.y) < 1.0 and o.carried_by == null and not o.pod_saved \
			and (_main == null or _main.training == null)
	return o is Wingman and o.alive and o.phase == "pod" and o._land_t >= 0.0 and o._end_t < 0.0 \
		and o.carried_by == null and not o.pod_saved and o._pod != null and is_instance_valid(o._pod)


## This machine's own human, sat in LastResort's pod: their LastResort; an AI pilot (or a guest's stand-in): null.
static func _seat(o):
	return Game.last_resort if o == Game.player and not (o is Wingman) else null


static func carrying(carrier) -> bool:
	if carried.has(carrier.get_instance_id()):
		return true
	for v in held.values():
		if int(v[0]) == int(carrier.slot):
			return true
	return false


## Is this pilot's hand carrying a pod? (RemotePilot: the gun that hand had stays on the hip, from what's already known.)
static func holding(slot: int, hand: int) -> bool:
	for v in held.values():
		if int(v[0]) == slot and int(v[1]) == hand:
			return true
	return false


## The pilot in a slot, on this machine: me, another human's or AI's stand-in, or (host) an AI pilot.
static func pilot(slot: int):
	var p = Game.player
	if p != null and is_instance_valid(p) and int(p.slot) == slot:
		return p
	if _main != null and is_instance_valid(_main) and _main.remotes.has(slot):
		return _main.remotes[slot]
	for w in Game.wing:
		if is_instance_valid(w) and int(w.slot) == slot:
			return w
	return null


static func load_of(carrier):
	var e = carried.get(carrier.get_instance_id())
	return e[1] if e != null else null


## Where the carrying hand is (world, game coordinates).
static func hand_pos(carrier, hand: int) -> Vector3:
	var h := HAND_AT
	if hand == 1:
		h.x = -h.x
	return (carrier.pos as Vector3) + Basis(Vector3.UP, float(carrier.yaw)) * h


## Where a pod in that hand is: on the real palm, on this screen's picture of the carrier (a model not posed, far off: its usual place).
static func pod_at(carrier, hand: int, foot := false) -> Vector3:
	var mdl = model_of(carrier)
	if mdl != null and mdl.is_inside_tree() and mdl.posed() and hand < mdl.rifles.size():
		return (mdl.rider_xform(hand).origin if foot else mdl.carry_at(hand)) + Game.origin
	return hand_pos(carrier, hand) - Vector3(0, 1.6, 0)


## The block's picture on this screen.
static func _pod_node(o, lr) -> Node3D:
	if lr != null:
		return lr.epod if o.phase == "pod" else null
	var n = o.get("_pod" if o.phase == "pod" else "_figure") if o != null else null
	return n if n != null and is_instance_valid(n) else null


## A pilot's machine as this screen draws it (the local pilot's is main's).
static func model_of(c):
	if c == null or not is_instance_valid(c):
		return null
	var mdl = c.get("model")
	if mdl == null and c == Game.player and _main != null:
		mdl = _main.player_model
	return mdl if mdl != null and is_instance_valid(mdl) else null


## Can this carrier grab `o` now (in reach, low and slow enough, a hand to spare)?
static func can_grab(carrier, o, hand: int) -> bool:
	if not grabbable(o) or carrying(carrier) or carrier.phase != "mech" or carrier.downed or carrier.pinned:
		return false
	if float(carrier.agl) > GRAB_AGL or Vector2(carrier.vel.x, carrier.vel.z).length() > GRAB_V:
		return false
	return hand_pos(carrier, hand).distance_to(o.pos) < GRAB_R + 6.0


## The nearest grabbable pod within r m of p (any flight's), or null.
static func nearest_pod(p: Vector3, r: float):
	var best = null
	var bd := r
	for w in Game.wing + ([] if _main == null or not is_instance_valid(_main) else _main.remotes.values()):  # (and the other humans')
		if grabbable(w):
			var d: float = (w.pos as Vector3).distance_to(p)
			if d < bd:
				bd = d
				best = w
	return best


static func grab(carrier, o, hand: int) -> bool:
	if not can_grab(carrier, o, hand):
		return false
	carried[carrier.get_instance_id()] = [carrier, o, hand, int(o.slot), String(o.phase)]
	if not home.has(carrier.get_instance_id()):
		var h0: Vector3 = carrier._home_pt if carrier is Wingman and carrier._home_pt != Vector3.INF else _hstart.get(int(carrier.slot), carrier.pos)
		home[carrier.get_instance_id()] = _goal_for(h0, o.pos)
	_since[carrier.get_instance_id()] = float(_main.mission_t) if _main != null else 0.0
	_look[carrier.get_instance_id()] = 0.0
	if o is RemotePilot and Game.swarm != null:
		Game.swarm.shake_off(int(o.slot), 99)  # (the host's swarm: whatever was gnawing at a guest's pod falls off)
	var dropped: bool = carrier is Wingman and carrier.two_guns()  # (both hands full: that gun's let go, for good; PodCarry's "podc" tells every screen)
	if dropped:
		carrier.lose_hand_gun(hand)
	_tell(int(o.slot), int(carrier.slot), hand, S_TAKEN, dropped)
	if carrier is Wingman and not carrier.model.holster_arm[hand]:
		carrier.model.holster_hand(hand, true)  # (one gun: to the hip, while it carries)
	if carrier is Wingman:
		carrier.haf = false
	grabs += 1
	LogBatch.out("PODCARRY %s grabs %s%s (%s hand), %.0f m from its home" % [_cs(carrier), _cs(o), "" if o.phase == "foot" else "'s pod", "left" if hand == 0 else "right",
		(home[carrier.get_instance_id()] as Vector3).distance_to(carrier.pos)])
	return true


## The player's empty hand reaching (HandGrab): a pod in reach is what it takes. True: taken.
static func player_grab(p, hand: int) -> bool:
	if _off:
		return false
	var o = nearest_pod(hand_pos(p, hand), GRAB_R + 6.0)
	if o == null or not can_grab(p, o, hand):
		return false
	if Net.is_host():
		return grab(p, o, hand)
	Net.send_fx("podg", Vector3(int(o.slot), hand, int(p.slot)), Vector3.ZERO)  # (a guest: the host's word; the hand reaches meanwhile, as it does for anything)
	return true


## SET DOWN WHERE YOU WANT (the Developer 2026-12-18: "allow dropping it where you want, e.g. safe zone"; the player's I
## held with a pod in hand, PodPickup): the pod is put on the ground under the hand. At a safe point (safe_at) that's the
## delivery (saved); anywhere else it's not saved: the pod lands there, its pilot sitting tight for a pickup again
## (Wingman._pod_wait; a guest's own pod: the short plain fall of a drop). Never on the water (PodPickup says so first:
## dry_under). A guest asks the host ("podg", b.x 1).
static func set_down(carrier) -> bool:
	if Net.is_host():
		for k in carried.keys():
			var e: Array = carried[k]
			if e[0] != carrier:
				continue
			var o = e[1]
			var h: Vector3 = home.get(k, carrier.pos)
			var at := _spot(carrier, o, int(e[2]))
			if not _dry(at):
				LogBatch.out("PODCARRY %s won't set %s's pod down on the water" % [_cs(carrier), _cs(o)])
				return false
			if safe_at(at, h, true):
				_deliver(k, carrier, o)
				return true
			if o is Wingman and o.phase == "foot":
				_stand(o)
			elif o is Wingman:
				o.pos.y = _ground(o.pos) + EjectPod.REST_H  # (on the ground under the hand, on its airbags: a deck or a roof there too)
				o.vel = Vector3.ZERO
				o._land_t = 0.0  # (landed now: the wait for a pickup starts again)
				o._eject_plan.erase("drop")
				if o._pod != null and is_instance_valid(o._pod):
					(o._pod as EjectPod).landed = true
			put_downs += 1
			LogBatch.out("PODCARRY %s sets %s's pod down %.0f m from home: not saved, waiting for a pickup" % [_cs(carrier), _cs(o), Vector2(carrier.pos.x - h.x, carrier.pos.z - h.z).length()])
			_tell(int(e[3]), -1, 0, S_DROP)
			_release(k, carrier, o, "set down")
			return true
		return false
	for ks in held:
		if int(held[ks][0]) == int(carrier.slot):
			Net.send_fx("podg", Vector3(int(ks), int(held[ks][1]), int(carrier.slot)), Vector3(1, 0, 0))
			return true
	return false


## The host's word to every machine, and to this one.
static func _tell(owner_slot: int, carrier_slot: int, hand: int, stage: int, dropped := false) -> void:
	_apply(owner_slot, carrier_slot, hand, stage, dropped)
	Net.send_fx("podc", Vector3(owner_slot, carrier_slot, hand), Vector3(stage, 1 if dropped else 0, 0))


## main.gd _on_fx: "podg" a guest's reach, on the host; "podc" the host's word, on the others.
static func on_fx(kind: String, a: Vector3, b: Vector3) -> void:
	if kind == "podg":
		if Net.is_host():
			var c = pilot(int(a.z))
			if b.x > 0.5:
				if c != null and set_down(c):  # (a guest's I held: set it down where they are)
					LogBatch.out("PODCARRY a guest's set-down done")
				return
			var o = pilot(int(a.x))
			if c != null and o != null and grab(c, o, int(a.y)):
				LogBatch.out("PODCARRY a guest's grab granted")
	elif not Net.is_host():
		_apply(int(a.x), int(a.y), int(a.z), int(b.x), b.y > 0.5)


## What every machine keeps of it, and the seat's side on the machine whose pilot is in the pod.
static func _apply(owner_slot: int, carrier_slot: int, hand: int, stage: int, dropped := false) -> void:
	var o = pilot(owner_slot)
	var lr = _seat(o) if o != null else null
	if stage == S_TAKEN:
		var c = pilot(carrier_slot)
		var cm = model_of(c)
		if cm != null and dropped:
			cm.drop_gun(hand)  # (it leaves the hand on every screen, from this one message)
		if lr != null and o.phase == "mech":
			return  # (back in a machine: the host hears it and lets go)
		held[owner_slot] = [carrier_slot, hand]
		if cm != null:
			var nd := _pod_node(o, lr)
			if nd != null and o.phase == "foot":
				nd.set_meta("rider", true)  # (MechModel._seat_pods: on the palm, upright)
				nd.set("anim", "sit")
			cm.set_carry(hand, true, nd)
		if o != null:
			o.carried_by = c
			o.set("carried_hand", hand)
		if lr != null:
			if o.phase == "foot":
				lr.foot_taken()
			else:
				lr.pod_taken()
		if c != null and c == Game.player and not Net.is_host() and _main != null:
			_main.hud.toast("PILOT IN HAND - TAKE THEM HOME" if o != null and o.phase == "foot" else "POD SECURED - RETURN TO BASE", 2.5)  # (a guest's grab: the host said yes)
		return
	var was = held.get(owner_slot)
	if was != null:
		var wc = pilot(int(was[0]))
		var cm = model_of(wc)
		if cm != null:
			cm.set_carry(int(was[1]), false)
		if wc != null and wc == Game.player:
			PodPickup.released(stage, o != null and o.phase == "foot")  # (this machine's player carried it: set down says so; the rifle the pickup put on the hip, back)
	held.erase(owner_slot)
	if o == null:
		return
	o.carried_by = null
	if stage == S_SAFE:
		o.pod_saved = true
	var fig = o.get("_figure")
	if fig != null and is_instance_valid(fig) and fig.has_meta("rider"):
		fig.remove_meta("rider")
		fig.transform = Transform3D.IDENTITY
		fig.set("anim", "auto")
	if lr != null and o.phase == "foot" and o.alive:
		lr.foot_down(stage == S_SAFE)
	if lr != null and o.phase == "pod":
		if stage == S_DROP:
			lr.pod_dropped()
		elif stage == S_SAFE:
			lr.pod_set_down()


## (guests) Every physics tick: no HAF with a pod in hand; the pod's place is PilotMech's and RemotePilot's own.
static func client_tick(main) -> void:
	if main != _main:
		reset(main)
	if _test != "":
		load("res://scripts/pod_drop_test.gd" if _test.begins_with("drop_") else "res://scripts/pod_net_test.gd").step(main, _test)
	if not held.is_empty() and main.player.haf and carrying(main.player):
		main.player._end_haf("off")


## Every physics tick (main.gd, host): the carried pods ride in their hands; delivered, set down; carriers in trouble drop.
static func tick(main) -> void:
	if main != _main:
		reset(main)
	for p in [main.player] + main.remotes.values():
		if p != null and is_instance_valid(p) and p.alive and p.phase == "mech" and not _hstart.has(int(p.slot)):
			_hstart[int(p.slot)] = p.pos  # (where they deliver, a human's: where they started)
	if _test != "":
		load("res://scripts/pod_drop_test.gd" if _test.begins_with("drop_") else "res://scripts/pod_net_test.gd").step(main, _test)
	if carried.is_empty():
		return
	for k in carried.keys():
		var e: Array = carried[k]
		var c = e[0]
		var o = e[1]
		var hand: int = e[2]
		if is_instance_valid(o) and o is RemotePilot and o.alive and String(e[4]) == "pod" and o.phase == "foot":
			e[4] = "foot"  # (a guest who climbed out as the hand closed: carried on foot)
		if not is_instance_valid(o) or not o.alive or o.phase != String(e[4]):
			_tell(int(e[3]), -1, hand, S_GONE)
			_release(k, c, null, "its pilot's gone")
			continue
		if not is_instance_valid(c) or not c.alive or c.phase != "mech" or c.downed or c.pinned:
			_drop(k, c, o, "the carrier's down")
			continue
		if c.get("haf") == true and c.has_method("_end_haf"):
			c._end_haf("off")  # (no HAF with a pod in hand)
		if not (o is RemotePilot):  # (a guest's game moves its own pod: _apply told it)
			o.pos = pod_at(c, hand, o.phase == "foot")
			o.vel = c.vel
		var h: Vector3 = home.get(k, c.pos)
		var at := _spot(c, o, hand)
		# (each tick at home, four times a second elsewhere: the BETA scan's in it)
		if (_home_near(at, h) or Engine.get_physics_frames() % 15 == 0) and safe_at(at, h):
			_deliver(k, c, o)
		elif c is Wingman:
			_rethink(k, c, at, h)


## WHERE A POD IS SAVED (NDIV-40, list item 56: a pod by THE SEAWALL, either side, was saved at once: every live registered
## ally counted as a friendly unit, the wall's own guns and its walkway's tanks among them; a saved pod is out of the fight,
## so the BETA on the beach left it be). ONE RULE FOR EVERY MAP: never on the water (a deck over it only), never with the
## BETA by it (_clear: up and about, or a formation), and it's
##   - A NAMED PLACE: within DELIVER_R m of a custom mission's POD DROP POINT, of the carrier's home (its start, the sortie's
##     RTB point; a carrier's deck: within DECK_R of its spot (_home_for), set down by hand (by_hand: PodPickup's I hold)
##     anywhere on that ship's deck) or of the mission's "ride_home" (GroundRide.home, where the tanks take a pilot); a home on
##     the sea side of THE SEAWALL only if it's nowhere near it (_inside);
##   - on a walled coast (SeawallSite: THE SEAWALL): behind the wall (the town it stands for); the wall itself and the beach
##     are the fight. Let go of by hand: anywhere past its land face. By itself: WALL_DEEP m in, no formation within AUTO_CLEAR m
##     (a player 2026-12-22: "Ai friend take my pod but he drop me outside the wall": put down at the foot of the wall the
##     moment the carrier was over it, the herd still coming at it); within WALL_FAR m of the wall only (SADO ISLAND's is one
##     bay's, the rest of the island nothing to do with it);
##   - elsewhere: within DELIVER_R * 0.6 m of a friendly army vehicle out of the fight (Allies' own reading: no formation
##     within its CONTACT_R these 4 s, nothing clinging); by itself, no formation within AUTO_CLEAR m either.
## Host only (the Allies' contact and the swarm are the host's).
static func safe_at(p: Vector3, h: Vector3, by_hand := false) -> bool:
	if not _dry(p):
		return false
	for q in points:
		if _home_near(p, q):
			return _clear(p, SAFE_CLEAR)
	if _home_near(p, h) or (by_hand and _on_ship(p)) or (GroundRide.home != Vector3.INF and _home_near(p, GroundRide.home)):
		return _inside(p) and _clear(p, SAFE_CLEAR)
	var clear := SAFE_CLEAR if by_hand else AUTO_CLEAR
	var sw = SeawallSite.current
	if sw != null and is_instance_valid(sw) and _wall_d(sw, p) < WALL_FAR:
		return _behind_wall(sw, p, 5.0 if by_hand else WALL_DEEP) and _clear(p, clear)
	return _friend_near(p) and _clear(p, clear)


## Not on the wrong side of THE SEAWALL: behind it, or so far from it that the wall's nothing to do with it (no wall: anywhere).
static func _inside(p: Vector3) -> bool:
	var sw = SeawallSite.current
	return sw == null or not is_instance_valid(sw) or _behind_wall(sw, p) or _wall_d(sw, p) > WALL_FAR


## Could a carrier take a pod to this place now?
static func _goal_ok(q: Vector3) -> bool:
	return q != Vector3.INF and _dry(q) and (_inside(q) or points.has(q)) and _clear(q, SAFE_CLEAR)


## WHERE A CARRIER GOES WITH IT, its own home `h0`, the pod at `from`: the nearest of the mission's POD DROP POINTS; else home;
## else the ride home; each only while it's safe there. None safe: the clearest ground round about (_clearest).
static func _goal_for(h0: Vector3, from: Vector3) -> Vector3:
	var best := Vector3.INF
	for q in points:
		if _goal_ok(q) and (best == Vector3.INF or _flat(q, from) < _flat(best, from)):
			best = q
	if best != Vector3.INF:
		return best
	var h := _home_for(h0, from)
	if _goal_ok(h):
		return h
	if GroundRide.home != Vector3.INF and _goal_ok(GroundRide.home):
		return GroundRide.home
	var c := _clearest(from)
	return c if c != Vector3.INF else h


## The best of the ground round `from` when nowhere named is safe: dry, on the right side of THE SEAWALL, the furthest from the
## BETA for the way there. INF: none.
static func _clearest(from: Vector3) -> Vector3:
	var best := Vector3.INF
	var bs := -INF
	for r in [600.0, 1500.0, 3000.0, 5000.0]:
		for i in 12:
			var a := TAU * float(i) / 12.0
			var q := from + Vector3(sin(a), 0.0, cos(a)) * float(r)
			if absf(q.x) > EDGE or absf(q.z) > EDGE or not _dry(q) or not _inside(q):
				continue
			var s := minf(_herd_d(q), 3000.0) - float(r) * 0.3
			if s > bs:
				bs = s
				best = Vector3(q.x, Terrain.height(q.x, q.z), q.z)
	return best


## (an AI carrier, each RETHINK_S) Is where it's going still safe? The BETA there: somewhere else, while it flies. LATE_S on
## with it in hand: down wherever it's dry, on the right side of the wall and clear, rather than round and round with it.
static func _rethink(k: int, c, at: Vector3, h: Vector3) -> void:
	var t: float = _main.mission_t
	if t < float(_look.get(k, 0.0)):
		return
	_look[k] = t + RETHINK_S
	if t - float(_since.get(k, t)) > LATE_S and _dry(at) and _inside(at) and _clear(at, SAFE_CLEAR):
		LogBatch.out("PODCARRY %s has had the pod %.0f s: it goes down here" % [_cs(c), t - float(_since[k])])
		_deliver(k, c, carried[k][1])
		return
	if _goal_ok(h):
		return
	var n := _goal_for(c._home_pt if c._home_pt != Vector3.INF else h, at)
	if not n.is_equal_approx(h):
		home[k] = n
		LogBatch.out("PODCARRY %s: it isn't safe at (%.0f, %.0f) any more: takes the pod to (%.0f, %.0f), %.0f m off" % [_cs(c), h.x, h.z, n.x, n.z, _flat(n, at)])


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


static func _home_near(p: Vector3, h: Vector3) -> bool:
	return Vector2(p.x - h.x, p.z - h.z).length() < (DECK_R if h.is_equal_approx(deck_spot()) else DELIVER_R)


## Over the carrier's flight deck (its outline's box: the water round the bow's taper is _dry's to refuse).
static func _on_ship(p: Vector3) -> bool:
	var dk = ZoneFleet._deck
	if dk == null or dk.zone != Terrain.zone:
		return false
	var l: Vector3 = dk.inv * p
	return absf(l.x) < CarrierShip.DECK_W and l.z > CarrierShip.BOW_Z and l.z < CarrierShip.STERN_Z


## Behind the wall: on the land side of its nearest segment, `past` m past its land face (not on the walkway). The nearest
## segment, not SeawallSite._inland's cells: off them that falls back to THE SEAWALL's own arc, wrong on another walled zone.
static func _behind_wall(sw, p: Vector3, past := 5.0) -> bool:
	var p2 := Vector2(p.x, p.z)
	var si: int = sw._nearest_seg(p2)
	return si >= 0 and (p2 - sw.seg_a[si]).dot(sw.seg_n[si]) < -float(sw._hw) - past


## m from the wall's nearest segment.
static func _wall_d(sw, p: Vector3) -> float:
	var p2 := Vector2(p.x, p.z)
	var si: int = sw._nearest_seg(p2)
	return INF if si < 0 else p2.distance_to(Geometry2D.get_closest_point_to_segment(p2, sw.seg_a[si], sw.seg_b[si]))


## By a friendly army vehicle out of the fight (safe_at).
static func _friend_near(p: Vector3) -> bool:
	var al = Game.allies
	if al == null or not is_instance_valid(al):
		return false
	var since: float = float(al._t) - 4.0
	for u in al.vehicles:
		if u != null and u.alive and u.contact_t <= since and u.latched <= 0 and Vector2(u.pos.x - p.x, u.pos.z - p.z).length() < DELIVER_R * 0.6:
			return true
	return false


## No BETA by a spot: none up and about within SAFE_CLEAR m, no formation's edge within `r` m, asleep or not (a formation on the
## march isn't "up and about" to Swarm.nearest_active: a pod could be set down in the middle of one).
static func _clear(p: Vector3, r: float) -> bool:
	return Game.swarm == null or (Game.swarm.nearest_active(p, SAFE_CLEAR).is_empty() and _herd_d(p, r) == INF)


## m to the nearest living formation's edge (its outer radius; under 0 inside it), INF none within `most` m.
static func _herd_d(p: Vector3, most := INF) -> float:
	var best := most
	if Game.swarm != null:
		for b in Game.swarm.blobs:
			var q: Vector3 = b["pos"]
			var d := Vector2(q.x - p.x, q.z - p.z).length() - float(b.get("er", 0.0))
			if d < best and _living(b):
				best = d
	return best if best < most else INF


## Anything left of a formation (a spent one, a wave's reserve not up yet: its place is only a mark on the map).
static func _living(b: Dictionary) -> bool:
	for key in ["creatures", "dest"]:
		for c in b.get(key, []):
			if Swarm.balive(c):
				return true
	return false


## Ground a pod can sit on: land, or a deck over the sea (the carrier's, the wall's, a quay); not the water.
static func _dry(p: Vector3) -> bool:
	if not Terrain.has_sea() or Terrain.height(p.x, p.z) > Terrain.sea_level + 0.2:
		return true
	return Terrain.deck != null and float(Terrain.deck.top_at(p.x, p.z)) > Terrain.sea_level


## (PodPickup, before the I hold's set-down: every machine, from `held`) Is it land or a deck under this carrier's pod?
static func dry_under(carrier) -> bool:
	for v in held.values():
		if int(v[0]) == int(carrier.slot):
			return _dry(hand_pos(carrier, int(v[1])))
	return _dry(carrier.pos)


## Where a carried pod is (the host's reading: a guest's own from the hand that holds it).
static func _spot(c, o, hand: int) -> Vector3:
	return o.pos if not (o is RemotePilot) else hand_pos(c, hand) - Vector3(0, 1.6, 0)


## The floor under a pod at p, at its height (a deck, the wall's walkway, a roof under the hand: as the wing's own ground).
static func _ground(p: Vector3) -> float:
	return Terrain.decked(p, Terrain.height(p.x, p.z))


## Where a carrier takes a pod (at the grab): its home as it stands, but on a carrier mission the carrier's own deck (the
## Developer 2026-12-20, HIVE BEACH: the wing set the player's pod down in the ocean: home was the sortie's RTB point, the
## ship's middle, and anywhere within DELIVER_R of it, the sea round the hull mostly, counted), and never the water: a home
## over the sea with no ship is the first dry ground back toward the pod.
static func _home_for(h: Vector3, from: Vector3) -> Vector3:
	var dk := deck_spot()
	if dk != Vector3.INF and (Vector2(h.x - dk.x, h.z - dk.z).length() < SHIP_HOME_R or not _dry(h)):
		return dk
	if _dry(h):
		return h
	var to := Vector3(from.x - h.x, 0.0, from.z - h.z)
	var n := maxi(ceili(to.length() / 100.0), 1)
	for i in range(1, n + 1):
		var q := h + to * (float(i) / n)
		if _dry(q):
			return Vector3(q.x, Terrain.height(q.x, q.z), q.z)
	return from


## The carrier's deck spot a pod is taken to (world, on the deck's top: the deck's live frame, ZoneFleet's), INF with none.
static func deck_spot() -> Vector3:
	var dk = ZoneFleet._deck
	if dk == null or dk.zone != Terrain.zone:
		return Vector3.INF
	return dk.xf * (DECK_SPOT + Vector3(0.0, CarrierShip.DECK_Y, 0.0))


## (host) An AI pilot on foot, or this machine's own, put on their feet under the hand.
static func _stand(o) -> void:
	o.pos.y = _ground(o.pos)
	o.vel = Vector3.ZERO
	o.agl = 0.0


static func _deliver(k: int, c, o) -> void:
	if o.phase == "foot":
		if not (o is RemotePilot):
			_stand(o)
	elif not (o is RemotePilot):
		o.pos.y = _ground(o.pos) + EjectPod.REST_H  # (a deck under it: on the deck, not the seabed under the ship)
		o.vel = Vector3.ZERO
	_tell(int(o.slot), -1, 0, S_SAFE)
	saved += 1
	LogBatch.out("PODCARRY %s sets %s down: SAVED (ejected, alive, out of the fight) at (%.0f, %.0f, %.0f)" % [_cs(c), _cs(o), o.pos.x, o.pos.y, o.pos.z])
	if c is Wingman:
		if o.phase == "pod":
			c._say_if("podsafe_%s" % c.callsign)
		WingDecide.stat(c.pilot_class, "saved_pod")
	_release(k, c, o, "delivered")


static func _drop(k: int, c, o, why: String) -> void:
	dropped += 1
	LogBatch.out("PODCARRY %s drops %s's pod: %s" % [_cs(c), _cs(o), why])
	_tell(int(o.slot), -1, 0, S_DROP)  # (a human's falls from where it is: PilotMech._pod_step's plain fall)
	if o is Wingman and o.phase == "foot":
		_stand(o)
	elif o is Wingman:
		o._land_t = -1.0  # (it falls from where it is: Wingman._update_out's drop)
		o._eject_plan = {"drop": true}
	_release(k, c, o, "dropped")


static func _release(k: int, c, o, why: String) -> void:
	if o != null and is_instance_valid(o):
		o.carried_by = null
	var e: Array = carried.get(k, [])
	carried.erase(k)
	_since.erase(k)
	_look.erase(k)
	if is_instance_valid(c) and c is Wingman and c.model != null and is_instance_valid(c.model) and not e.is_empty():
		c.model.holster_hand(int(e[2]), false)  # (the AI's gun back in the freed hand; the player draws their own: H)
	if why != "delivered":
		LogBatch.out("PODCARRY %s lets go: %s" % [_cs(c), why])


static func _cs(c) -> String:
	if c is Wingman:
		return c.callsign
	if c is RemotePilot:
		return "guest %s" % c.callsign
	return "the player"
