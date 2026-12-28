class_name WingPairs
extends RefCounted
## THE PAIRS (the Developer 2026-11-14: "a wing could be more loose since they always stay very close, so they fight a
## bit more independently or pick a wingmate so it's a group of 2 and another group of 2, instead of one big blob of 4";
## "generally follow their lead but also prioritise their own movement"). One shared system for the player's own flight
## in every mission (docs/wing_ai.md, THE PAIRS), the third user of WingElement (after REFUGEE's and THE CAPTAIN'S WING's
## second elements, which keep their own jobs: a wingman one of those owns is never touched here).
##
## Two elements: the flight's head (the player leading, or the AI One on the story's lead point) with the next of the
## flight; the other two, the lower slot leading. The player is always in one: not with the head, they lead the second.
##   - In the jump-mode fight (the flight lead off NOE: NOE formation flight is the regroup, everyone tight on the lead
##     as ever), with no order's focus on it (a focus, a hunted Laser-class group, the kill doctrine, a post, the story's
##     own flight: both pairs on the one target, as ever), an AI second-element lead (able, flying) gets a point of its
##     own (a Story.Lead, handed through lead_for: its usual HOLD / ENGAGE fight round it). Once a second (THINK) the
##     point is put on a flank of the lead's fight, FLANK_D m out across the line from the lead to the nearest awake BETA
##     (FLANK_MIN .. FLANK_MAX), on the side with BETA to fight and not a swarm (SWARM_N within SEE_R), the side it's on
##     kept unless the other is clearly better (SIDE_KEEP, SIDE_MORE); not under the Laser-class's open ground (SKY:
##     pulled in to FLANK_MIN). It moves only when its spot is MOVE m off, at most every COMMIT s. With nothing in sight
##     for STUCK_T s and BETA near (a ridge, the town), the point walks in toward the nearest.
##   - Each element's wingman flies on its own lead (lead_for: the second element's lead, AI or human; the head's wingman
##     on the flight lead as ever), LOOSE m off it (green .. the best, on PILOT CLASS "hd"), on its back quarter
##     (Wingman.pair_flank, used only where the mission set no flank of its own). Their own movement comes first as it
##     always did: the dodges, THE TALL BODY, the engage out to a firing range (ENGAGE_PUSH), the step back from a crowd;
##     the lead is the spot they drift back to.
##   - A human who has left the flight (AWAY_R m off its lead, until back within BACK_R) or is out of the machine is in
##     no pair: the AI stay with the flight (the Developer 2026-12-16: "They shat themselves the moment we split").
##     Their wingman had them for a lead kilometres off: in formation on their NOE, never fighting, sent back and
##     forth alone across the BETA each time the flight lead set down or took off.
## NETWORK: host only (the AI wing is the host's); nothing new on the wire (NET_PROTOCOL unchanged). A human leading the
## second element: its AI wingman follows the human, no point. PERF: one or two WingElement.scan a second; every frame
## the point's move (FlightNav) and lead_for's compares.
## --wing-pairs=off: the old flight. --pairs-log: PAIRS lines (split, side, re-point, why it's off) and PAIRSPOS (every
## 2 s: the lead, slots 1-8, the point, BETA near: tools for top-down plots).
## WING SIZE 8 (list item 26): the flight's 05-08 (humans') pair up after the first two elements, the lower slot leading; an AI
## wingman that lands in one of those pairs (lower slots away) flies loose on its lead (_extra).

const THINK := 1.0
const FLANK_D := 260.0  # m across the fight's line from the lead
const FLANK_MIN := 150.0
const FLANK_MAX := 400.0
const FWD := 80.0  # m on toward the fight from level with the lead
const SEE_R := 420.0  # m round a flank point: BETA to fight there
const SCAN_R := 1200.0  # m round the lead: the fight's line (to the nearest awake BETA)
const SWARM_N := 18
const SIDE_KEEP := 1.5  # x: the other side must have this many times the work to swap (and SIDE_MORE more)
const SIDE_MORE := 3.0
const MOVE := 80.0
const COMMIT := 6.0
const SKY := 25.0
## SPLIT IN TWO (LeadOrders "split", the flight lead's order): the same pairs, drawn in near enough to help each other.
const SPLIT_D := 150.0  # m across from the lead (FLANK_D)
const SPLIT_FWD := 30.0
const SPLIT_MAX := 190.0  # m the second element's point is from the lead at most
const SPLIT_MOVE := 40.0
const SPLIT_COMMIT := 2.0
const SPLIT_LOOSE := 45.0  # m: each wingman on its own lead, whatever their skill
const LOOSE := Vector2(40.0, 80.0)  # m on its lead: green .. the best
const STUCK_T := 3.0  # s the second element's lead has had nothing in sight with BETA near: the point walks in
const CONTACT_R := 420.0  # m: BETA this near the second element's lead: its point's moves are fought through, not flown (for 0.8.0)
const STUCK_IN := 0.5  # of the way to the nearest
const AWAY_R := 800.0  # m off the flight's lead: a human further off has left it (no AI wingman goes along)
const BACK_R := 500.0  # ...until this close again

static var off := "--wing-pairs=off" in OS.get_cmdline_user_args()
static var _log := "--pairs-log" in OS.get_cmdline_user_args()

var m  # main.gd
var lead := Story.Lead.new()  # Three's point
var on := false  # the second element on its point
var _alt := 12.0
var _t := 0.0
var _side := 0.0
var _commit := 0.0
var _to := Vector3.INF
var _bl: Wingman = null  # the second element's lead (AI: on the point)
var _bf: Wingman = null  # its wingman
var _bf_lead = null  # ...the lead it flies on (the second element's lead, AI or human), null: not paired
var _extra := {}  # (WING SIZE 8) a later pair's AI wingman -> the lead it flies on
var _stuck := 0.0
var _why := ""
var _gone := {}  # slot -> true: a human away from the flight (_away)
var _pos_t := 0.0


func _init(main_node) -> void:
	m = main_node
	lead.slot = 3  # (the second element's point)


## The lead a wingman of the flight flies on: `base` (what the story / main hands it) unless it's one of the pairs.
func lead_for(wm, base):
	var ol = LeadOrders.lead_for(wm)
	if ol != null:
		return ol  # (THE FLIGHT LEAD'S ORDER: scripts/lead_orders.gd)
	if off:
		return base
	if on and wm == _bl:
		return lead
	if _bf_lead != null and wm == _bf:
		return _bf_lead
	if _extra.has(wm):
		return _extra[wm]
	return base


## Host, every frame after the wing's updates.
func tick(dt: float) -> void:
	LeadOrders.tick(dt)
	if not off:
		_t -= dt
		_commit -= dt
		if _t <= 0.0:
			_t = THINK
			_think()
		if on and _to != Vector3.INF:
			_alt = WingElement.fly(lead, _to, _alt, dt)
			if lead.noe and not Wingman._skill_off and _bl != null and is_instance_valid(_bl) and _bl.latched + _bl._near_n + int(_bl._near_me < CONTACT_R) > 0:
				lead.noe = false  # (IN CONTACT: they shift to the new flank in jump mode, firing: never formation flight through the herd)
	if _log:
		_pos_t -= dt
		if _pos_t <= 0.0:
			_pos_t = 2.0
			var bits := []
			var base = _base()
			if base != null:
				bits.append("L %.0f,%.0f" % [base.pos.x, base.pos.z])
			for sl in range(1, Net.MAX_PILOTS + 1):
				var w = _in(sl)
				if w != null:
					bits.append("%d %.0f,%.0f" % [sl, w.pos.x, w.pos.z])
			if on:
				bits.append("P %.0f,%.0f" % [lead.pos.x, lead.pos.z])
			var bs := []
			if base != null and Game.swarm != null:
				for c in Game.swarm._active:
					var cp: Vector3 = Swarm.bpos(c)
					if Swarm.balive(c) and bs.size() < 60 and Vector2(cp.x - base.pos.x, cp.z - base.pos.z).length() < 900.0:
						bs.append("%.0f,%.0f" % [cp.x, cp.z])
			LogBatch.out("PAIRSPOS %.1f %s %s | B %s" % [m.mission_t, "on" if on else "off", " ".join(bits), " ".join(bs)])


func _base():
	return m.story.flight_lead() if m.story != null else m.player  # (the host at 01 leading: HOST SETTINGS > LEAD: YOU)


## Which machine is in this slot: a Wingman, the player, a human guest, or null.
func _in(slot: int):
	if m.player != null and m.player.slot == slot:
		return m.player
	if m.remotes.has(slot) and is_instance_valid(m.remotes[slot]):
		return m.remotes[slot]
	return m._wingman(slot)


func _able(w, base) -> bool:
	if not (w is Wingman) or not w.alive or w.phase != "mech" or w.downed or w.pinned or w.scripted or w.going_home \
			or w.panic != "" or w.berserk or w.rearming or w.story_post != Vector3.INF or not w.focus_c.is_empty() \
			or w.focus_blob >= 0 or w.hunt_nest >= 0 or w.doctrine != "" or w.rescue_role == "rescue" or w.rescue_role == "carry" \
			or not w.order_mode in ["", "split"]:
		return false
	# (a wingman the story hands some other lead (an element's, the other flight's, a rescue's) is that system's)
	return m.story == null or m.story.leader_for(w) == base


## (the log: why a wingman isn't free for the pairs)
func _busy(w, base) -> String:
	if not (w is Wingman):
		return "human" if w != null else "none"
	for k in ["scripted", "going_home", "berserk", "rearming", "downed", "pinned"]:
		if bool(w.get(k)):
			return k
	if w.story_post != Vector3.INF:
		return "a post"
	if not w.focus_c.is_empty() or w.focus_blob >= 0 or w.hunt_nest >= 0:
		return "an order's focus"
	if w.doctrine != "":
		return "doctrine " + w.doctrine
	if not w.order_mode in ["", "split"]:
		return "the lead's order: " + w.order_mode
	if m.story != null and m.story.leader_for(w) != base:
		return "another system's lead"
	return "down / panic / rescue"


## Is this human off on their own (far from the flight's lead), or out of the fight?
func _away(slot: int, w, base) -> bool:
	if w is Wingman or w == base or base == null:
		_gone.erase(slot)
		return false
	if not bool(w.alive) or String(w.phase) != "mech":
		return true
	var d := Vector2(w.pos.x - base.pos.x, w.pos.z - base.pos.z).length()
	var gone: bool = d > (BACK_R if _gone.has(slot) else AWAY_R)
	if gone != _gone.has(slot):
		_say("slot %d %s the flight, %.0f m off its lead" % [slot, "has left" if gone else "is back with", d])
		if gone:
			_gone[slot] = true
		else:
			_gone.erase(slot)
	return gone


func _think() -> void:
	var base = _base()
	var fight: bool = base != null and not bool(base.noe) and Terrain.interior == null
	# The flight (slots 1-8: AI of this flight, the player, human guests) and its head (the one at the lead)
	var head = null
	var rest := []
	for sl in range(1, Net.MAX_PILOTS + 1):
		var w = _in(sl)
		if w == null or (w is Wingman and m.story != null and m.story.leader_for(w) != base and not _ours(w)):
			continue
		if _away(sl, w, base):
			continue
		if w == base:
			head = w
		elif head == null and w is Wingman and base is Story.Lead and w.slot_offset == Vector3.ZERO:
			head = w  # (the AI flying the story's lead point: One)
		else:
			rest.append(w)
	# (WING SIZE 8: any beyond the first two elements in pairs, the lower slot leading: an AI wingman there loose on its lead)
	var extra := {}
	for i in range(3, rest.size() - 1, 2):
		var xw = rest[i + 1]
		if xw is Wingman and fight and _able(xw, base):
			extra[xw] = rest[i]
	for w in _extra:
		if is_instance_valid(w) and not extra.has(w):
			w.pair_flank = Vector3.INF
	_extra = extra
	for w in _extra:
		_loose(w, 1.0, true)
	# Two elements: the head with the next; the other two, the lower slot leading; the player always in one, leading the
	# second if not with the head
	var af = null
	var bl = null
	var bf = null
	var you = m.player
	if rest.size() >= 1:
		if you in rest and rest[0] != you and rest.size() >= 3:
			af = rest[0]
			bl = you
			bf = rest[1] if rest[2] == you else rest[2]
		else:
			af = rest[0]
			if rest.size() >= 3:
				bl = rest[1]
				bf = rest[2]
	_loose(af, -1.0, fight and _able(af, base))
	var was := on
	var why := ""
	if not fight:
		why = "the flight lead in NOE (formation: the regroup)" if base != null else "no lead"
	elif bl == null:
		why = "no second element"
	elif not (bl is Wingman):
		why = "a human leads it" if bl != you else "you lead it"
	elif not _able(bl, base):
		why = "its lead not free: " + _busy(bl, base)
	_bl = bl if bl is Wingman else null
	on = why == "" and _bl != null
	# The second element's wingman: loose on its lead (an AI on its point, or a human)
	var bf_on: bool = fight and bf is Wingman and _able(bf, base) and bl != null and (on or not (bl is Wingman))
	_bf = bf if bf is Wingman else null
	_bf_lead = bl if bf_on else null
	_loose(bf, 1.0, bf_on)
	if not on:
		if was:
			_say("off: %s" % why)
		_to = Vector3.INF
		_stuck = 0.0
		if _bl != null and was:
			_bl.pair_flank = Vector3.INF
		return
	if not was:
		_alt = WingElement.lead_from(lead, [_bl] + ([_bf] if bf_on else []), float(base.yaw), false)
		_side = 0.0
		_commit = 0.0
	_bl.pair_flank = Vector3(0.0, 0.0, 5.0)  # (the second element's lead is the point: its own HOLD / ENGAGE round it)
	_place(base, not was)
	# (no shot from out there: nothing it can see though BETA are near (a ridge, the town): the point walks in on them)
	if _bl._target.is_empty() and _bl._near_me < SEE_R:
		_stuck += THINK
	else:
		_stuck = 0.0
	if _stuck >= STUCK_T and _to != Vector3.INF:
		var nb := WingElement.scan([["s", _bl.pos, SEE_R]])
		if nb.has("s"):
			var np: Vector3 = nb["s"][1]
			_to = _to.lerp(np, STUCK_IN)
			_to.y = Terrain.height(_to.x, _to.z)
			if LeadOrders.split():
				_to = _near(base.pos, _to, SPLIT_MAX)
			_commit = COMMIT
			_say("no shot for %.0f s: in toward the nearest, %.0f m off" % [_stuck, Vector2(np.x - _bl.pos.x, np.z - _bl.pos.z).length()])
		_stuck = 0.0


## (a wingman of this flight the story hands some other lead because it's ours: our point)
func _ours(w) -> bool:
	return m.story.leader_for(w) == lead


## The point: on a flank of the lead's fight.
func _place(base, fresh: bool) -> void:
	var bp: Vector3 = base.pos
	var near := WingElement.scan([["n", bp, SCAN_R]])
	var axis: Vector3
	if near.has("n"):
		var np: Vector3 = near["n"][1]
		axis = Vector3(np.x - bp.x, 0.0, np.z - bp.z)
	else:
		axis = Vector3(-sin(float(base.yaw)), 0.0, -cos(float(base.yaw)))
	if axis.length() < 1.0:
		axis = Vector3(0.0, 0.0, -1.0)
	axis = axis.normalized()
	var perp := Vector3(-axis.z, 0.0, axis.x)
	if _side == 0.0:
		_side = 1.0 if (lead.pos - bp).dot(perp) >= 0.0 else -1.0  # (the side the pair's on already)
	var tight := LeadOrders.split()
	var cand := {}
	for s in [1.0, -1.0]:
		cand[s] = bp + perp * s * (SPLIT_D if tight else FLANK_D) + axis * (SPLIT_FWD if tight else FWD)
	var seen := WingElement.scan([["r", cand[1.0], SEE_R], ["l", cand[-1.0], SEE_R]])
	var work := {1.0: _work(seen.get("r", [])), -1.0: _work(seen.get("l", []))}
	var side := _side
	if float(work[-side]) > float(work[side]) * SIDE_KEEP + SIDE_MORE:
		side = -side
	var to: Vector3 = cand[side]
	if WingElement.sky_low(to, SKY):
		to = bp + perp * side * (SPLIT_D * 0.6 if tight else FLANK_MIN) + axis * FWD * 0.5  # (under the Laser-class's open ground: in nearer the lead's cover)
	var d := Vector3(to.x - bp.x, 0.0, to.z - bp.z)
	to = bp + d.limit_length(SPLIT_MAX if tight else FLANK_MAX)
	to.y = Terrain.height(to.x, to.z)
	if fresh or _to == Vector3.INF or (_commit <= 0.0 and Vector2(to.x - _to.x, to.z - _to.z).length() > (SPLIT_MOVE if tight else MOVE)):
		if fresh or side != _side:
			_say("%s on the %s flank, %.0f m off the lead (work r %.1f l %.1f)" % ["split" if fresh else "swap",
				"right" if side > 0.0 else "left", d.length(), float(work[1.0]), float(work[-1.0])])
		_side = side
		_to = to
		_commit = SPLIT_COMMIT if tight else COMMIT


static func _near(o: Vector3, q: Vector3, r: float) -> Vector3:
	var v := o + Vector3(q.x - o.x, 0.0, q.z - o.z).limit_length(r)
	v.y = Terrain.height(v.x, v.z)
	return v


## How much fighting a flank has: the BETA there (none: 0), a swarm worth nothing.
static func _work(r: Array) -> float:
	if r.is_empty():
		return 0.0
	var n := int(r[2])
	return 0.0 if n >= SWARM_N else float(n)


## A wingman loose on its lead (or back to the mission's / the table's spot).
func _loose(w, side: float, use: bool) -> void:
	if not (w is Wingman):
		return
	if not use:
		if w != _bl or not on:
			w.pair_flank = Vector3.INF
		return
	var d := SPLIT_LOOSE if LeadOrders.split() else lerpf(LOOSE.x, LOOSE.y, w._dza_skill())
	w.pair_flank = Vector3(side * d * 0.7, 0.0, d * 0.7)  # (its lead's back quarter, x right, z behind)


func _say(s: String) -> void:
	if _log:
		LogBatch.out("PAIRS %.1f %s" % [m.mission_t if "mission_t" in m else 0.0, s])
