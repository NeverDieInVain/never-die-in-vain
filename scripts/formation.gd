class_name Formation
extends RefCounted
## Formation lock: a sticky flying assist (local input only, nothing on the network).
##
## WHO: only ever the flight's COMMANDER, over the IFF / formation link:
##   a story mission: its commander (the story block's "commander", else the first of its
##     "flight": Tachibana, Kurenai). Not an acting leader: if she's gone, the link's gone;
##   a sortie: the wing's lead player (01 if a human flies it, else the host, whom the AI wing
##     flies on). If that's YOU, there's nobody to lock on: F switches the feature on / off;
##   a modular sortie (LASERJAGD: the story sequencer with no cast flight): slot 01, the SL (an AI
##     wingman, a co-op human or you). The acting SL who takes over the supply calls when 01 is
##     gone (StorySortie.sl) has no link authority: no lock, as in a story.
## Commander dead, ejected or absent: no lock, no auto lock; F only says
## "NO FLIGHT LEAD - FORMATION LINK DOWN". has_command_link() is the same authority check the
## story's slave override uses (only a commander with the link can slave your TSF).
##
## WHERE: your own slot in the flight's shape (slot_spot()), on the commander's flight path:
##   a story: the story block's "player_offset" [x, y, z] if it has one (x right, z behind, the
##     wingmen's slot_offset frame), else the free mirror of a wingmate's slot (story_02's 04 on
##     the left, mirroring 03), else the tail of the box straight behind the lead, a rank at a
##     time (story_01 / tutorial_02's 04: 140 m behind Tachibana, between 05 and 08);
##   a sortie: main.gd's SLOT_OFFSET, the diamond the AI wing flies (04: 110 m behind 01),
##     relative to the commander's slot; a human whose spot is taken by a lower-numbered
##     human's moves back a rank (deterministic: both work out the same).
##   The AI use the same offsets in NOE and HAF, and so does this.
## A slot a wingmate moves into (a story "slots" cue) is given up for the next free one.
##
## HOW: velocity matched to the commander plus a closing speed into the slot that eases off as
## it gets there (CLOSE_*: no snap, no overshoot from a long way out), wide of any wingmate on
## the way (PASS: round the commander, never through her, to a slot ahead), the commander's height
## over the ground under YOU (never under the ground ahead: _formation_flight), and under the
## Laser-class ceiling in NOE. HAF: the commander's height, a track into the slot and a speed
## between HAF_SLOW and boost (PilotMech._haf_flight).
##
## Auto lock: in NOE (or HAF) within RANGE of your slot, roughly matching the commander's speed
## and heading, the flight keys let go for ACQUIRE_T: it locks ("FORMATION LOCKED — FOLLOWING
## <commander>"). The mouse still aims (head and guns). A sustained flight input (WASD, Space,
## C, Alt, Q/E held past BREAK_T), a stance change, the commander lost, or F breaks it
## ("FORMATION RELEASED"). After any break it won't lock again BY ITSELF for COOLDOWN (60 s).
## F = "I want to rejoin / I want this off":
##   locked                                  -> break formation (the feature stays on);
##   commander's link down                   -> the HUD note, nothing else;
##   commander flying within REJOIN_RANGE    -> lock now, cooldown or not (feature on if off);
##   you command / nobody to join            -> the feature on / off (Game.formation_on, saved).
## A manual lock ignores keys held when F was pressed: the break count starts once they're let go.
## Never while a test or story autopilot flies (main.gd sets `allowed`), bar --auto=formation.
## --formlog (or any --shots run): "FORMSLOT t err dist" once a second while locked.

const RANGE := 250.0  # m: how close to your slot you must be for it to lock by itself
const MATCH_V := 20.0  # m/s: relative speed counted as "matched"
const MATCH_HDG := deg_to_rad(30.0)
const MIN_SPEED := 15.0  # m/s: the lead must be flying somewhere, not hanging still
const ACQUIRE_T := 1.0  # s matched with the keys let go
const BREAK_T := 0.5  # s of held flight input that breaks it (taps and the mouse don't)
const COOLDOWN := 60.0  # s after a break before it locks again BY ITSELF (F rejoins any time)
const REJOIN_RANGE := 1500.0  # m: F locks on the commander flying within this, any bearing
const LOST_RANGE := 2000.0  # m: drifted this far apart: it lets go
const CLEAR := 45.0  # m: a slot this close to a wingmate's isn't free
const RANK := 70.0  # m: a rank's depth when the flight's shape doesn't say
const CLOSE_MAX := 90.0  # m/s: the most it closes on the slot at (over the commander's speed)
const CLOSE_ACC := 10.0  # m/s^2: ...easing off so it arrives without overshooting
const CLOSE_K := 0.6  # 1/s: ...and, close in, a gentle pull
const NOE_TOP := 235.0  # m/s: the AI wing's FORMATION_TOP (a TSF on the deck, catching up)
const LINK_DOWN := "NO FLIGHT LEAD - FORMATION LINK DOWN"

var m  # main.gd
var p: PilotMech
var allowed := true
var leader = null  # Wingman / RemotePilot while locked (always the commander)
var label := ""  # the commander's callsign (HUD)
var changed_at := -100.0  # when it last locked or let go (s, ticks clock): the HUD bar's fades
var locks := 0  # (tests)
var breaks := 0
var slot_err := -1.0  # m: flat distance from the slot while locked (tests, logs)
var _slot := Vector3.ZERO  # our slot on the commander, in its heading frame (x right, z behind)
var _slot_t := 0.0  # re-checks the slot's still free
var _ceil := INF  # the laser ceiling (feet, world y) over us, NOE
var _ceil_t := 0.0
var _obst := -INF  # the highest roof / tree on the way (world y), NOE
static var _old_ceil := "--formceil-old" in OS.get_cmdline_user_args()  # (tests: the old height rule, for a before / after: _steer)
const FF_AHEAD := 0.25  # s: the ground's rise this far along our way is the climb fed forward (_steer, our own height)
const HOP_MIN := 3.0  # m: a roof or tree ahead the feet can't clear by this much under the ceiling's cap lets go (_steer, update)
const HOP_GONE := "FORMATION RELEASED - COLLISION WARNING"  # (the Developer 2026-12-21: read as a collision warning; red, CollisionWarn's tone: update)
var _hop_blocked := false  # (_steer) the last look: the way ahead needs a hop over the cap
var y_own := NAN  # (tests, --auto=ceilform) the last _steer's height terms, world y: the commander's height over our ground,
var y_cap := NAN  # ... the ceiling's cap (feet, less 4 m), the commander's own height (+ the slot's), the roofs' (+ 10 m)
var y_lead := NAN
var y_obst := NAN
var _log_t := 0.0
var _log := false
var _cand = null
var _cand_t := 0.0
var _input_t := 0.0
var _cool := 0.0
var _armed := true  # the held-key break counts (false after a manual lock until the keys are let go)


func _init(main) -> void:
	m = main
	p = main.player
	_log = "--formlog" in OS.get_cmdline_user_args() or main.shots_dir != ""


func locked() -> bool:
	return leader != null


# --- command authority ---

## The flight's commander: a Wingman / RemotePilot, `p` itself (you lead), or null (dead or
## absent). Ejected counts as gone: no machine, no link.
func commander():
	if m.story != null and bool(m.story.data.get("open_map", false)):
		return _slot_flier(_host_slot())  # (an open map: the wing flies on the host, Story.flight_lead; never the host on the wing)
	if m.story != null and m.story.sortie:
		# A modular sortie (LASERJAGD): the story block has no cast flight; the SL is slot 01 of the
		# base's own wing (an AI wingman, a co-op human, or you). Dead: the link's down (an acting SL
		# runs the supply calls (StorySortie.sl) but has no IFF / formation authority).
		# THE CAPTAIN'S WING: Capt. Kurenai (the story's "commander_slot") leads while she's up,
		# whoever flies slot 01 (a human in 01 flies under her: the Developer, 2026-10-11).
		var cap := int(m.story.data.get("commander_slot", 0))
		if cap > 0:
			var k = _slot_flier(cap)
			if k != null:
				return k
		return _slot_flier(SORTIE_SL_SLOT)
	if m.story != null:
		var d: Dictionary = m.story.data
		var cs := String(d.get("commander", d["flight"][0]["cs"] if not d.get("flight", []).is_empty() else ""))
		var w = m.story.flight.get(cs)
		return w if _up(w) else null
	return _slot_flier(_mp_commander_slot())


## Whoever flies wing slot `slot`: you, a wingman / remote pilot (alive, in the machine), or null.
func _slot_flier(slot: int):
	if slot == p.slot:
		return p
	for w in Game.wing:
		if int(w.slot) == slot:
			return w if _up(w) else null
	return null


## A modular sortie's flight lead: slot 01 (Radio.leader_slot, the follow block's "who").
const SORTIE_SL_SLOT := 1


## Is there a commander over the link (alive, in the machine) other than you? The story's slave
## override asks this too: only a commander with link authority can slave a wingmate's TSF.
func has_command_link() -> bool:
	var c = commander()
	return c != null and c != p


## A sortie's lead: 01 if a human flies it, else the host (the AI wing flies on the host).
func _mp_commander_slot() -> int:
	if not Net.online():
		return p.slot
	if Net.is_human(1):
		return 1
	return _host_slot()


func _host_slot() -> int:
	if Net.online():
		for s in Net.roster:
			if int(Net.roster[s].get("peer", -1)) == 1:
				return int(s)
	return p.slot


func _up(w) -> bool:
	return w != null and is_instance_valid(w) and w.alive and w.phase == "mech"


# --- F and the per-step update ---

## F: break formation if locked; the link down: say so; else rejoin the commander now (cooldown
## or not); else switch the feature on / off (saved).
func press() -> void:
	if forced():
		return  # (the story holds it: F doesn't let go)
	if locked():
		release("F")
		return
	var c = commander()
	if c == null:
		m.hud.toast(LINK_DOWN)
		if _log:
			LogBatch.out("FORMATION %.1f F: %s" % [m.mission_t, LINK_DOWN])
		return
	if c != p and _can_fly() and _valid(c) and _flat(c.pos - p.pos) < REJOIN_RANGE:
		if not Game.formation_on:
			Game.formation_on = true
			Game.save_setting("controls", "formation_lock", true)
		_lock(c)
		_armed = false  # (keys held as F went down don't break it)
		return
	toggle()


## The feature on / off (saved); off lets go of any lock.
func toggle() -> void:
	Game.formation_on = not Game.formation_on
	Game.save_setting("controls", "formation_lock", Game.formation_on)
	if not Game.formation_on and locked():
		release("off")
	m.hud.toast("FORMATION LOCK ENABLED   [F]" if Game.formation_on else "FORMATION LOCK DISABLED   [F]")


func _can_fly() -> bool:
	return allowed and p.alive and p.phase == "mech" and not p.downed and not p.jump_lost and p.noe


## A story's "form_lock" cue (the Developer 2026-10-18, report #4: "formation lock the player's TSF behind the
## LT, forced, for the short scene before she's lasered, so they see it"): locked on the commander in `slot`
## (her heading frame: x right, z behind, y up) for `secs`, whatever the feature's switch, the keys or an
## autopilot; it lets go when the time's up or she's gone (lost: the lock's own rule).
var force_until := -1.0
var _force_slot := Vector3.ZERO


func force(slot: Vector3, secs: float) -> void:
	_force_slot = slot
	force_until = m.mission_t + secs
	if locked():
		_slot = slot
	if _log:
		LogBatch.out("FORMATION %.1f forced: slot %s for %.0f s" % [m.mission_t, slot.round(), secs])


func forced() -> bool:
	return force_until > 0.0 and m.mission_t < force_until


func _force_tick() -> void:
	var c = commander()
	if c == null or c == p or not _valid(c) or not p.alive or p.phase != "mech" or p.downed or p.jump_lost:
		force_until = -1.0
		if locked():
			release("lost")
		return
	if not p.noe and p.agl > 3.0:
		p.set_noe(true)  # (flying, in whatever stance: the lock flies it in NOE)
	if not p.noe:
		return
	var why := _danger_ahead()
	if why != "":
		force_until = -1.0  # (a scene's lock too: never flown into the big ones)
		if locked():
			release(why)
			m.hud.toast("FORMATION RELEASED - %s AHEAD" % why.to_upper(), 2.5)
		return
	if not locked():
		_lock(c)
		_armed = false
	_slot = _force_slot
	_input_t = 0.0
	_steer(m.get_physics_process_delta_time())
	if _log:
		_log_t -= m.get_physics_process_delta_time()
		if _log_t <= 0.0:
			_log_t = 1.0
			LogBatch.out("FORMSLOT %.1f err %.1f m  dist %.0f m  dy %.1f (forced)" % [m.mission_t, slot_err, _flat(leader.pos - p.pos), p.pos.y - leader.pos.y])


## Each physics step, before the player's machine moves.
func update(dt: float) -> void:
	_cool = maxf(_cool - dt, 0.0)
	if force_until > 0.0:
		if forced():
			_force_tick()
			return
		force_until = -1.0
		if locked():
			release("forced: over")
	if not Game.formation_on or not _can_fly():
		if locked():
			release("mode" if Game.formation_on and allowed else "off")
		_cand = null
		return
	var moving := _flight_input()
	if locked() and absf(float(p.roll)) > 0.01:
		p._roll_settle = true  # (slaved, the machine is flown level: rolled or inverted when it took over, it rights itself; the Developer 2026-10-27 #2)
	if locked():
		if not _valid(leader) or leader != commander() or _flat(leader.pos - p.pos) > LOST_RANGE:
			release("lost")
			return
		if not moving:
			_armed = true
		_input_t = _input_t + dt if moving and _armed else 0.0
		if _input_t >= BREAK_T:
			release("input")
			return
		_danger_t -= dt
		if _danger_t <= 0.0:
			_danger_t = 0.25
			var why := _danger_ahead()
			if why != "":
				release(why)
				m.hud.toast("FORMATION RELEASED - %s AHEAD" % why.to_upper(), 2.5)
				return
		if _hop_blocked:
			release("a hop over the laser ceiling")
			m.hud.toast(HOP_GONE, 2.5)  # (in red: hud.gd _haf_message)
			CollisionWarn.cue(m)  # (THE COLLISION WARNING's own tone: one collision cue in the game, never two on top of each other)
			return
		_slot_t -= dt
		if _slot_t <= 0.0:
			_slot_t = 1.0
			if not _slot_free(_slot, leader):
				var was := _slot
				_slot = slot_spot(leader)
				if _log:
					LogBatch.out("FORMATION %.1f slot %s taken: now %s" % [m.mission_t, was.round(), _slot.round()])
		_steer(dt)
		if _log:
			_log_t -= dt
			if _log_t <= 0.0:
				_log_t = 1.0
				var near := INF  # (the closest wingmate: never jammed into one)
				for w in Game.wing:
					if w.alive:
						near = minf(near, _flat(w.pos - p.pos))
				LogBatch.out("FORMSLOT %.1f err %.1f m  dist %.0f m  nearest %.0f m  dy %.1f  %d km/h" % [m.mission_t, slot_err, _flat(leader.pos - p.pos), near, p.pos.y - float(p.formation.get("y", p.pos.y)), p.speed_kmh()])
		return
	if _cool > 0.0 or moving:
		_cand = null
		return
	var c = _candidate()
	if c != _cand:
		_cand = c
		_cand_t = 0.0
	if c == null:
		return
	_cand_t += dt
	if _cand_t >= ACQUIRE_T:
		_lock(c)


## Let go of the lock. why: input, mode (stance change), lost (the commander), off, F, slave.
## THE LOCK LETS GO in front of the big ones (the Developer 2026-10-27: "the slave drove me into the back of a
## Destroyer"): low (under DANGER_AGL over the ground) with a Destroyer- or Grappler-class within DANGER_R in the way
## it's going (inside DANGER_COS of its flight path), the lock hands the machine back. "" if clear.
const DANGER_R := 160.0
const DANGER_AGL := 25.0
const DANGER_COS := 0.75
var _danger_t := 0.0


func _danger_ahead() -> String:
	if Game.swarm == null or float(p.agl) > DANGER_AGL:
		return ""
	var v := Vector3(p.vel.x, 0.0, p.vel.z)
	if v.length() < 5.0:
		return ""
	var vn := v.normalized()
	for c in Wingman._pg_near(Game.swarm, p.pos, DANGER_R):
		var k := String(Swarm.bkind(c))
		if k != "destroyer" and k != "grappler":
			continue
		var d := Vector3(Swarm.bpos(c).x - p.pos.x, 0.0, Swarm.bpos(c).z - p.pos.z)
		if d.length() > 1.0 and d.normalized().dot(vn) > DANGER_COS:
			return "Destroyer-class" if k == "destroyer" else "Grappler-class"
	return ""


func release(why: String) -> void:
	if not locked():
		return
	leader = null
	p.formation = {}
	_hop_blocked = false
	slot_err = -1.0
	_cool = COOLDOWN
	_input_t = 0.0
	_armed = true
	breaks += 1
	changed_at = Time.get_ticks_msec() * 0.001  # (the HUD's green bar: "FORMATION RELEASED")
	if m.shots_dir != "" or _log:
		LogBatch.out("FORMATION %.1f disengaged (%s)" % [m.mission_t, why])


func _lock(c) -> void:
	leader = c
	_cand = null
	_input_t = 0.0
	locks += 1
	_slot = slot_spot(c)
	_slot_t = 1.0
	_ceil_t = 0.0
	_log_t = 0.0
	label = m.hud.callsign(int(c.slot)) if "slot" in c else str(c.callsign)
	_steer(0.0)
	changed_at = Time.get_ticks_msec() * 0.001  # (the HUD's green bar fades in)
	if m.shots_dir != "" or _log:
		LogBatch.out("FORMATION %.1f locked on %s  slot %s  slot err %.0f m  dist %.0f m" % [m.mission_t, label, _slot.round(), slot_err, (p.pos - c.pos).length()])


# --- the slot ---

## Our slot on commander `c`, in its heading frame (x right, z behind).
func slot_spot(c) -> Vector3:
	if m.story != null:
		return _story_slot(c)
	return _mp_slot(c)


## A story: "player_offset", else a free mirror of a wingmate's slot (the shallowest, left
## first), else the tail straight behind the lead a rank at a time. Relative to the commander's
## own slot (she isn't always on the lead point).
func _story_slot(c) -> Vector3:
	var d: Dictionary = m.story.data
	var base: Vector3 = c.slot_offset if "slot_offset" in c else Vector3.ZERO
	var own = (d.get("flight_slots", {}) as Dictionary).get("0%d" % int(p.slot))
	if own is Array and (own as Array).size() == 3 and m.story.sortie:
		return Vector3(float(own[0]), float(own[1]), float(own[2])) - base  # (a sortie's own place for this slot: LASERJAGD - ANIME's formation)
	if d.has("player_offset"):
		var o: Array = d["player_offset"]
		return Vector3(float(o[0]), float(o[1]), float(o[2])) - base
	var offs := _story_offsets(null)
	var depth := INF
	for o in offs:
		if o.z > 1.0:
			depth = minf(depth, o.z)
	if depth == INF:
		depth = RANK
	var picks: Array = []
	for o in offs:
		var mo := Vector3(-o.x, 0.0, o.z)
		if absf(o.x) > 1.0 and o.z > 1.0 and _free_of(mo, offs):
			picks.append(mo)
	picks.sort_custom(func(a: Vector3, b: Vector3): return a.z < b.z or (a.z == b.z and a.x < b.x))
	# A sortie's co-op humans (not in the story's flight): each lower-numbered one (not the lead)
	# takes the free spot before ours (both work out the same).
	var ahead := 0
	if m.story.sortie and Net.online():
		for w in Game.wing:
			var s := int(w.slot)
			if s < p.slot and s != int(c.slot) and Net.is_human(s):
				ahead += 1
	if picks.size() > ahead:
		return picks[ahead] - base
	ahead -= picks.size()
	for k in range(2, 9):
		var t := Vector3(0.0, 0.0, depth * k)
		if _free_of(t, offs):
			if ahead <= 0:
				return t - base
			ahead -= 1
	return Vector3(-depth, 0.0, depth * 9.0) - base


## The live flight's slot offsets (the lead's frame), but `skip`'s.
func _story_offsets(skip) -> Array:
	var offs: Array = []
	for cs in m.story.flight:
		var w = m.story.flight[cs]
		if w != skip and w.alive:
			offs.append(Vector3(w.slot_offset.x, 0.0, w.slot_offset.z))
	return offs


## A sortie: the AI wing's diamond (main.gd SLOT_OFFSET), relative to the commander's slot. A
## lower-numbered human with the same spot keeps it; this one drops back a rank.
func _mp_slot(c) -> Vector3:
	var so_v = (m.get_script() as GDScript).get("SLOT_OFFSET")  # (.get: main.gd is a layer chain, the constant map holds only the top layer's)
	var so: Dictionary = so_v if so_v is Dictionary else {}
	if (m.mission_data.get("formation", {}) as Dictionary).has("slots"):
		so = {}  # (the mission's own places: main.gd slot_off)
		for k in 9:
			so[k] = m.slot_off(k)
	var cs := int(c.slot)
	var mine: Vector3 = so.get(p.slot, Vector3(0, 0, 110)) - so.get(cs, Vector3.ZERO)
	var taken: Array = [Vector3.ZERO]  # (the commander)
	for w in Game.wing:
		var s := int(w.slot)
		if s != cs and s < p.slot and (Net.is_human(s) or w is Wingman):
			taken.append(so.get(s, Vector3(0, 0, 110 + 40 * s)) - so.get(cs, Vector3.ZERO))
	for i in 6:
		if _free_of(mine, taken):
			break
		mine.z += RANK
	return mine


func _free_of(spot: Vector3, offs: Array) -> bool:
	for o in offs:
		if Vector2(spot.x - o.x, spot.z - o.z).length() < CLEAR:
			return false
	return true


## Still ours? (a story "slots" cue can move a wingmate into it)
func _slot_free(spot: Vector3, c) -> bool:
	if m.story == null:
		return true
	var base: Vector3 = c.slot_offset if "slot_offset" in c else Vector3.ZERO
	return _free_of(spot + base, _story_offsets(c))


## Where the slot is in the world now.
func _slot_world(c) -> Vector3:
	return c.pos + Basis(Vector3.UP, _heading(c)) * Vector3(_slot.x, 0.0, _slot.z)


## Our slot on the commander, flown as a velocity: its velocity plus a closing speed into the
## slot that eases off as it arrives; its height over the ground under us (under the laser
## ceiling in NOE, but over the roofs and trees on the way); its heading.
func _steer(dt: float) -> void:
	var hdg := _heading(leader)
	var err := _slot_world(leader) - p.pos
	err.y = 0.0
	var d := err.length()
	slot_err = d
	var close := minf(minf(CLOSE_MAX, sqrt(2.0 * CLOSE_ACC * d)), CLOSE_K * d)
	var lv := Vector3(leader.vel.x, 0.0, leader.vel.z)
	var dir := _around(err / d, d) if d > 0.5 else Vector3.ZERO
	var v: Vector3 = lv + dir * close
	var top := PilotMech.HAF_BOOST_SPEED if p.haf else NOE_TOP
	v = v.limit_length(maxf(top, lv.length() + 30.0))  # (a flight faster than our top: still a margin to catch up)
	var y: float
	var vy: float = leader.vel.y
	if p.haf or bool(leader.haf) or forced():
		y = float(leader.pos.y) + _slot.y  # (forced: at her height, right where the slot is)
	else:
		y = Terrain.height(p.pos.x, p.pos.z) + maxf(float(leader.agl), 3.0) + _slot.y
		_ceil_t -= dt
		if _ceil_t <= 0.0 and m.lasers != null:
			_ceil_t = 0.25
			var btop := LaserNet.body_top(p.stance)
			_ceil = float(m.lasers.feet_ceiling(p.pos.x, p.pos.z, btop)[0])
			# Roofs and trees on the way (the flight path, and the line into the slot): hopped
			# like the story's autopilot does, 10 m clear (a village at 450 km/h kills surest).
			var hv := Vector3(p.vel.x, 0.0, p.vel.z)
			if not _old_ceil and hv.length() > 40.0:
				# (at NOE speed the sky ahead too, as the wing's (Wingman.CEIL_AHEAD): under the line before the ridge is crested)
				var q := p.pos + hv * Wingman.CEIL_AHEAD
				_ceil = minf(_ceil, float(m.lasers.feet_ceiling(q.x, q.z, btop)[0]))
			_obst = m._obstacle_top(hv, maxf(250.0, hv.length() * 3.0)) if m.props != null else -INF
			if d > 30.0 and m.props != null:
				_obst = maxf(_obst, m._obstacle_top(err, minf(d, 600.0)))
		y_own = y
		y_cap = _ceil - 4.0
		y_lead = float(leader.pos.y) + _slot.y
		y_obst = _obst + 10.0
		if _old_ceil:
			y = minf(y, maxf(_ceil - 4.0, float(leader.pos.y) + _slot.y))  # (_formation_flight still keeps it over the ground ahead)
			y = maxf(y, _obst + 10.0)
		else:
			# THE CEILING IN FORMATION (a player report, 0.7.9: "Weird Laser Ceiling tomfoolery during culling missions"): the
			# ceiling over US caps it, 4 m under as the wing's (Wingman._laser_cap), and nothing lifts us over it. The trees'
			# hop did (10 m over the highest on the next 3 s, whatever the sky: forced on THE LINE, the lock took you from 13 to
			# 31 m over the ground into a 23 m sight line and the Laser-class charged on you, while the wing beside you flew on
			# at 12-14 m through the same wood: their hulls shrug off trees, yours doesn't), and so could her height (counted
			# over the cap: her ceiling isn't yours) and her climb rate (her ground isn't yours). A hop that won't fit under
			# the cap hands the machine back (update: HOP_MIN): over or through is the pilot's call, never the lock's. Her
			# height over the ceiling only when the story takes her up there itself (its climb out: the Developer 2026-10-18,
			# report #3, "formation lock puts me well below her vertically instead of tightly in formation at her level").
			var cap := _ceil - 4.0
			if leader is Wingman and float(leader.story_alt) >= 0.0:
				cap = maxf(cap, float(leader.pos.y) + _slot.y)
			elif not is_inf(_ceil):
				# (her climb and sink are over her own ground, not ours (they lifted you over the ceiling as she crested a
				# rise): the rise and fall of the ground under us instead)
				var hv2 := Vector3(p.vel.x, 0.0, p.vel.z) * FF_AHEAD
				vy = (Terrain.height(p.pos.x + hv2.x, p.pos.z + hv2.z) - Terrain.height(p.pos.x, p.pos.z)) / FF_AHEAD
			y = minf(y, cap)
			y = maxf(y, minf(_obst + 10.0, cap))  # (a roof or a tree hopped as far as the ceiling allows)
			_hop_blocked = _obst + HOP_MIN > cap
	v.y = vy
	var track := atan2(-v.x, -v.z) if Vector2(v.x, v.z).length() > 5.0 else hdg
	p.formation = {"vel": v, "y": y, "yaw": hdg, "track": track, "spd": Vector2(v.x, v.z).length()}


## The way into the slot, round any wingmate on the line there (a slot ahead of the commander,
## from behind: past her PASS m wide, on the side we're already on, not through her; the others
## PASS_WING m). The velocity loop lags, so the margin's wide.
const PASS := 120.0
const PASS_WING := 55.0


func _around(dir: Vector3, d: float) -> Vector3:
	var best := dir
	var first := INF  # (the nearest one in the way is the one to get round)
	for w in Game.wing:
		if not w.alive or w == p:
			continue
		var r := PASS if w == leader else PASS_WING
		var rel := Vector3(w.pos.x - p.pos.x, 0.0, w.pos.z - p.pos.z)
		var along := rel.dot(dir)
		if along < 0.0 or along > d - 20.0 or along >= first:
			continue
		var side := rel - dir * along
		if side.length() >= r:
			continue
		var out := -side.normalized() if side.length() > 1.0 else Vector3(-dir.z, 0.0, dir.x)
		best = (rel + out * r).normalized()  # (just wide of it)
		first = along
	return best


## Auto lock: only the commander, near our slot, matched.
func _candidate():
	var c = commander()
	if c == null or c == p or not _valid(c):
		return null
	var hv := Vector3(p.vel.x, 0.0, p.vel.z)
	if hv.length() < MIN_SPEED:
		return null
	var cv := Vector3(c.vel.x, 0.0, c.vel.z)
	if cv.length() < MIN_SPEED or (c.vel - p.vel).length() > MATCH_V:
		return null
	if absf(wrapf(_heading(c) - atan2(-hv.x, -hv.z), -PI, PI)) > MATCH_HDG:
		return null
	var keep := _slot
	_slot = slot_spot(c)
	var near := _flat(_slot_world(c) - p.pos) < RANGE
	_slot = keep
	return c if near else null


func _valid(w) -> bool:
	if w == null or not is_instance_valid(w) or not w.alive or w.phase != "mech" or w.downed:
		return false
	return float(w.agl) > 2.0 or bool(w.noe)  # flying, not standing on its legs


## The way a TSF is going (its flight path; its hull heading when it's barely moving).
func _heading(w) -> float:
	var v: Vector3 = w.vel
	if Vector2(v.x, v.z).length() > 5.0:
		return atan2(-v.x, -v.z)
	return float(w.yaw)


## Flight keys held this step (taps don't last BREAK_T; the mouse isn't counted).
func _flight_input() -> bool:
	return absf(p._axis("back", "fwd", "w")) > 0.3 or absf(p._axis("left", "right", "d")) > 0.3 \
		or absf(p._axis("roll_right", "roll_left", "roll")) > 0.3 or p._held("dodge", "dodge") \
		or p._held("descend", "descend") or p._held("jump", "jump")


func _flat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()
