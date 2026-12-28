class_name TsfFight
extends Node
## THE TSF FIGHT (INTERCEPT, the Developer 2026-11-22: "a TSF vs TSF mission where we intercept rebel forces / unlisted black ops
## TSFs up to no good"; docs/missions/intercept_design.md). One SHARED system for TSFs on the other side, so any mission can name
## them (a mission's story "tsf_fight" block; StorySortie makes this). Host only drives them.
##
##   The machines   Wingmen in their own slots (SLOT0..), hostile, in Game.wing (the snapshot, the swarm's targets) but on no one's
##                  side: owns() keeps them off the roster, out of IFF, red on the HUD and the radar. Unmarked dark paint.
##   Before         they fly their route behind their own lead (`lead`, a Story.Lead), or wait landed / hidden (cache, bait).
##   The fight      "tsf_engage": every hostile and every AI wingman of the flight is driven here (story_post / story_face,
##                  hold_fire: their own guns stay on the BETA only when no TSF is in sight): the simulator's cat and mouse
##                  (SimBout) on open ground: what it can see (eyes, line of sight over the ground and the buildings), what a
##                  teammate called, where a round came from; STRIKE out in the open, BREAK out of sight, SNEAK round, HUNT the
##                  last word. The player is free.
##   The rounds     every round of the sortie is tagged while this lives (Weapons._spawn "tsf") and tested here against the
##                  other side's machines (step_round): REAL damage, by the part the round met (SimBout's zones): a hostile's
##                  through Wingman.take_damage, ours through main's _on_swarm_hit (the player's sword / shield defences, a guest
##                  by Net). Full damage to RANGE_FULL m, none past RANGE_NONE m.
##   Ground or air  each machine fights one of two ways and changes with the fight (_style_think): on the GROUND (the cat and
##                  mouse above: firing spots on its legs and jets) or in the AIR (scripts/tsf_air.gd: firing passes at NOE
##                  speed, extend and turn, pursuit, jinks, popping up over cover). Air when the target's flying or running,
##                  when it's far, out in the open, for the better pilots; ground in broken country, near, low on propellant,
##                  its jump units gone. A mission's "style" ("ground" / "air" / "mix", the default) sets what's allowed.
##   The break      half of them down, or their leader: the rest scatter for `flee` (cue "tsf_break" too), flying if they can
##                  (a chase); a fleeing machine ESCAPE_R m clear of every one of ours is gone (escaped). "tsf_runner": the leader alone.
##
## Groups (a mission maker's enemy TSFs, scripts/custom_missions/placements.gd "enemy_tsf"; the Developer 2026-12-23): "tsf_fight"
## {"groups": [{id, at, count, class, face (compass deg), orders, route, runs, reserve}]}. Each has its own lead point, its own slots
## (from SLOT0 in the list's order, the same on every machine) and its own fight; class Grp. HOLD: landed at its point; PATROL: round
## its route; ROUTE: along it once and gone at its end; ATTACK: at the nearest of ours. One of ours in sight inside ENGAGE_R, or a round
## on one of them, and that group fights; ours of the flight AND the TSF FLIGHTs within JOIN_R of it fight back, and go back to what
## they were doing when it's down, gone, or running too far off (CHASE_R of the player). Left alone (nobody within LOSE_R for LOSE_S)
## they go back to theirs. None of INTERCEPT's own chatter. `live` is set only while some of them are on the field: the rounds' test and
## the slower tracers cost nothing before and after. A mission of ours with one block of settings (INTERCEPT, the arena) is one Grp, as before.
##
## Cues: tsf_engage, tsf_break, tsf_runner, tsf_more [n, from(, class)], tsf_calloff. Until: tsf_contact (m), tsf_left (n alive and
## not fled), tsf_down (fraction destroyed), tsf_gone (none left on the field), tsf_breaking, tsf_escaped (n escaped).
## Multiplayer: the host flies and judges them. Their states, rounds and deaths go out as any AI wingman's (main's _net_send, Net.send_shot,
## Net.send_died); a guest draws each as a RemotePilot puppet made the first time its slot's state arrives (puppets, kept out of main's
## remotes: no grief, no debrief row). A guest's own rounds are judged against the puppets on its screen and the hits sent to the host
## (sortie_ev "tsf" {h: [[slot, part, dmg]...]}, batched, capped, checked: NET_RULES.md), the host applies them. The host's radio lines
## and escapes go to the guests as "tsf" {say} / {gone}. A round's copy from another machine (dmg 0) is drawn only, never judged.
## Tests: --tsf-log (the fight's log), --tsf-watch (the player out of it: invulnerable and ignored).

const TsfFit := preload("res://scripts/custom_missions/tsf_fit.gd")
const SLOT0 := 31
const N_MAX := 12
const COL := Color(0.24, 0.25, 0.27)
const LIVERY := {"main": "#3b3e42", "accent": "#26282b", "trim": "#1a1b1d", "pattern": "solid", "decals": {}}
const DMG_ROUND := 6.0  # (5 till 2026-11-23: AI against AI, 60-90 hits a kill and nobody went down in two minutes)  # a rifle round at full damage on PilotMech.PART_MAX (an arm 20 clean hits, the torso ~50 from the front)
const RANGE_FULL := 300.0
const RANGE_NONE := 1100.0
const HIT_R := 5.5
const NEAR_R := 28.0  # m: a round this close is a round at it (LOCKED ON's "shot at")
const VIEW_R := 1800.0
const VIEW_NEAR := 160.0
const VIEW_COS := -0.25
const FIRE_R := 750.0
const CLOSE_FIRE := 420.0  # m: this near it shoots whatever it was doing (snap shots on the move)
const CALL_ERR := 120.0
const SHOT_ERR := 60.0
const KNOWN_S := 30.0
const STRIKE_S := Vector2(4.5, 8.0)
const BREAK_S := Vector2(2.0, 3.5)
const SNEAK_S := 6.0
const SPOT_S := Vector2(2.5, 5.0)
const WANT_R := Vector2(220.0, 480.0)
const WEAVE := 18.0
const THINK := 0.3
const ENGAGE_R := 1400.0  # m: one of ours this close and in sight: they open fire on their own (no "tsf_engage" needed)
const ESCAPE_R := 3500.0
const SPREAD := {"ROOKIE": 0.05, "PILOT": 0.035, "VETERAN": 0.024, "ACE": 0.016, "KENSEI": 0.016}
const BREAK_AT := 0.5  # of them destroyed: the rest break
## BALANCE (the Developer 2026-11-23: "work on multiplayer then balancing"), the same rules for both sides:
const GUN_K := Vector2(0.5, 12.0)  # a round's damage scales with its gun's (Weapons' "dmg": the arm rifles ~1-1.5, the 57 mm AP 12, the 120 mm slug 60 capped)
const REACT := {"ROOKIE": 1.4, "PILOT": 1.0, "VETERAN": 0.7, "ACE": 0.45, "KENSEI": 0.45}  # s from first sight of a new target to the first round
## AIM (the Developer 2026-11-23: "pilots not having perfect leading skills when trailing fast moving targets"): a shooter's idea
## of its target's velocity catches up at TRACK per second (a dash throws it off until it does), and each burst leads by that times
## (1 +- LEAD_ERR) of the right amount.
const TRACK := {"ROOKIE": 1.5, "PILOT": 2.5, "VETERAN": 3.5, "ACE": 5.0, "KENSEI": 5.0}
const LEAD_ERR := {"ROOKIE": 0.55, "PILOT": 0.4, "VETERAN": 0.28, "ACE": 0.15, "KENSEI": 0.15}
## LOCKED ON: one of theirs firing at it in the last LOCK_SHOT s and a hit in the last LOCK_HIT s (or LOCK_HITS in LOCK_WIN s):
## the dashes (TsfAir.dash_chain); a machine on the ground under that bursts up into them.
const LOCK_SHOT := 0.8
const LOCK_HIT := 1.5
const LOCK_HITS := 2
const LOCK_WIN := 2.0
var _blk := {"A": {}, "B": {}}  # (--tsf-log: why each side's machines held fire, per reason)
var _dashes := {"A": 0, "B": 0}
const STICK_M := 200.0  # m: the target it's already on counts this much nearer (no flicking between targets, each costing a REACT)
const FOCUS_M := 250.0  # m: a target a teammate is already on counts this much nearer (fights end: someone goes down)
const MOVE_PEN := {"ROOKIE": 1.0, "PILOT": 0.85, "VETERAN": 0.6, "ACE": 0.35, "KENSEI": 0.35}  # how much of the shooting-on-the-move spread it pays (the Developer 2026-11-28: the ACE no threat)
# THE PRESS (the Developer 2026-11-28: "add what you think is needed"): at most PRESS_MAX of them shoot at the PLAYER at once;
# the rest still fly at you and sit on your tail, guns quiet, and take their turn (a turn PRESS_S, then PRESS_REST off while
# another waits). The AI wingmen are shot at by as many as pick them. Held fire: "slot".
const PRESS_MAX := 2
const PRESS_S := Vector2(4.0, 7.0)
const PRESS_REST := Vector2(1.5, 3.0)
const BURST := 10  # rounds a burst (was 6: two AI sides traded fire for minutes and nobody went down)
const BURST_GAP := Vector2(0.4, 0.9)  # s between bursts (was 0.6-1.4)
const DODGE_V := 100.0  # m/s across the line of fire: the spread doubles (a machine dashing sideways is hard to hit)

const JOIN_R := 2600.0  # m of a group that's fighting: ours join in
const LEAVE_R := 3600.0  # m from all of them: ours go back to what they were doing
const CHASE_R := 1800.0  # m from the player: one that runs further isn't chased by the AI
const LOSE_R := 4500.0  # m from all of ours for LOSE_S s: a group goes back to its orders
const LOSE_S := 15.0
const FLEE_M := 6000.0  # m: how far off a group with no "flee" of its own runs
const HOLD_SPEED := 90.0

static var live: TsfFight = null


## One group of them: its slots, its lead point, what it's up to.
class Grp:
	var id := ""
	var c := {}
	var own := false  # (a mission maker's: the rules in the header's "Groups")
	var slot0 := SLOT0
	var room := N_MAX  # slots it may use
	var n := 0  # slots used
	var lead := Story.Lead.new()
	var orders := ""
	var home := Vector3.ZERO
	var face := 0.0
	var route: Array = []
	var ri := 0
	var speed := 120.0
	var flee := Vector3.INF
	var parked := false
	var go_r := 0.0  # m: their route starts once one of ours is this close (0: at once)
	var going := true
	var here := false  # on the field (a reserve: once an event brings it)
	var engaged := false
	var breaking := false
	var total := 0
	var down := 0
	var escaped := 0
	var look_t := 0.0
	var lost_t := 0.0

	func has(slot: int) -> bool:
		return slot >= slot0 and slot < slot0 + room

var m: Node
var s: Node
var ss: Node
var cfg := {}
var gs: Array = []  # Grp
var own := false  # (the groups are a mission maker's)
var hostiles: Array = []  # Wingman
var st := {}  # instance id -> {side, mode, ...}
var engaged := false
var breaking := false
var total := 0
var down := 0
var escaped := 0
var _muster_t := 0.0
var _log := "--tsf-log" in OS.get_cmdline_user_args()
var _watch := "--tsf-watch" in OS.get_cmdline_user_args()
var _think_t := 0.0
var _log_t := 0.0
var _said := {}
var shots := {"A": 0, "B": 0}
var hits := {"A": 0, "B": 0}
var _host := true
var air: TsfAir = null  # (the host: the air fight's driver, every flying machine's Wingman.puppet)
var _style := "mix"
const STYLE_EVERY := 2.0  # s between a machine's ground-or-air looks
const STYLE_HOLD := 6.0  # s at least in one before it changes
const STYLE_AT := 0.5  # its air score over this: air (a hysteresis of STYLE_HYST either way)
const STYLE_HYST := 0.2
const STYLE_CLS := {"ROOKIE": -0.4, "PILOT": -0.2, "VETERAN": 0.1, "ACE": 0.3, "KENSEI": 0.3}
var puppets: Array = []  # (a guest: RemotePilot, one per slot of theirs whose state has arrived)
var _hitq: Array = []  # (a guest: its rounds' hits on the puppets, to the host)
var _hit_t := 0.0
var _press := {}  # a hostile's instance id -> its turn's end (mission_t)
var _evades := {}
var _gbudget := {}  # (the host: a guest slot -> [window start, hits taken in it])
const HIT_EVERY := 0.1
const HIT_CAP := 32  # hits in one message
const HIT_PER_S := 40  # hits a second from one guest (two rifles at 14 rounds a second, all hitting: 28)
const PARTS := ["torso", "l_arm", "r_arm", "l_leg", "r_leg"]
var _gfire := "--tsf-guest-fire" in OS.get_cmdline_user_args()
var _gf_t := 0.0
var _gsent := 0
var _gtaken := 0
var _gshots := 0


static func owns(slot: int) -> bool:
	return slot >= SLOT0 and slot < SLOT0 + N_MAX


## Is this machine one of them (a hostile here, or on a guest its puppet's slot)? In PvP (list item 38) a rival pilot too:
## red on the HUD, and never a friendly in the line of fire (Weapons.iff_scan).
static func is_hostile(w) -> bool:
	return w != null and ((w is Wingman and w.hostile) or owns(int(w.slot)) or (PvpMatch.live != null and PvpMatch.live.is_foe(int(w.slot))))


func setup(story, sortie, c: Dictionary) -> void:
	s = story
	ss = sortie
	m = story.m
	cfg = c
	_host = Net.is_host()
	_style = String(c.get("style", "mix"))
	if _host:
		air = TsfAir.new(self)
	if c.get("groups") is Array:
		_setup_own(c["groups"])
	else:
		live = self
		var g := _group(c)
		if _host:
			_spawn(int(c.get("count", 4)), g.home, g.face, c.get("classes", ["VETERAN"]), c.get("off", []), "", g)
		_tlog("TSFFIGHT setup: %d hostiles at (%.0f, %.0f), %s, route %d pts, flee %s%s" % [total, g.home.x, g.home.z, "parked" if g.parked else "flying", g.route.size(),
			"(%.0f, %.0f)" % [g.flee.x, g.flee.z] if g.flee.is_finite() else "-", "" if _host else " (guest: not flown here)"])
	if not _host and Net.online():
		Net.pilot_state.connect(_on_state)
		Net.pilot_died.connect(_on_pdied)
	if Net.online():
		Net.sortie_ev.connect(_on_net)
	if _watch:
		m.player.invuln = true


## A group from its settings: its lead point where it starts, headed down its route.
func _group(c: Dictionary) -> Grp:
	var g := Grp.new()
	g.c = c
	g.speed = float(c.get("speed", 120.0))
	for q in c.get("route", []):
		g.route.append(s.pt(q))
	if c.has("flee"):
		g.flee = s.pt(c["flee"])
	g.parked = bool(c.get("parked", false))
	g.go_r = float(c.get("go_r", 0.0))
	g.going = g.go_r <= 0.0
	g.home = s.pt(c.get("at", "start"))
	g.face = float(c.get("face", 0.0))
	if not g.route.is_empty():
		var to: Vector3 = g.route[0] - g.home
		if Vector2(to.x, to.z).length() > 1.0:
			g.face = atan2(-to.x, -to.z)
	g.lead.pos = Vector3(g.home.x, Terrain.height(g.home.x, g.home.z), g.home.z)
	g.lead.yaw = g.face
	g.lead.noe = not g.parked
	g.lead.agl = float(c.get("agl", 12.0))
	g.lead.slot = g.slot0
	gs.append(g)
	return g


## A mission maker's groups: slots shared out in the list's order, the ones that aren't an event's put down.
func _setup_own(list: Array) -> void:
	own = true
	var used := 0
	for x in list:
		if not (x is Dictionary and x.get("at") is Array) or used >= N_MAX:
			continue
		var c: Dictionary = x.duplicate(true)
		var orders := String(c.get("orders", "hold"))
		c["parked"] = orders == "hold"
		c["break"] = bool(c.get("runs", true))
		c["escape_at_end"] = orders == "route"
		c["face"] = -deg_to_rad(float(c.get("face", 0.0)))
		var g := _group(c)
		g.own = true
		g.id = String(c.get("id", ""))
		g.orders = orders
		g.room = mini(int(c.get("count", 4)), N_MAX - used)
		g.slot0 = SLOT0 + used
		g.lead.slot = g.slot0
		used += g.room
		if not bool(c.get("reserve", false)):
			_bring(g)
	LogBatch.out("TSFFIGHT %d groups of enemy TSFs: %s" % [gs.size(), ", ".join(PackedStringArray(gs.map(func(g): return "%s (%d %s, %s, slots %d-%d%s)" % [g.id, g.room,
		g.c.get("class", "PILOT"), g.orders, g.slot0, g.slot0 + g.room - 1, "" if g.here else ", later"])))])


func _bring(g: Grp) -> void:
	if g.here:
		return
	g.here = true
	if not _host:
		return
	live = self
	_spawn(g.room, g.home, g.face, [String(g.c.get("class", "PILOT"))], [], "", g)


## An event's ["tsf_spawn", id] (the host): a group that was to come later is there now. False: no such group, or it's come already.
func spawn(id: String) -> bool:
	for g: Grp in gs:
		if g.id == id and not g.here:
			_bring(g)
			LogBatch.out("TSFFIGHT %.1f %s: %d enemy TSFs in at (%.0f, %.0f)" % [m.mission_t, id, g.room, g.home.x, g.home.z])
			return true
	return false


## A group for the events (StoryEvents): [how many it is, down, got away]; [] no such group. One that isn't here yet: none of either.
## "": all the groups together.
func count_of(id: String, away := Callable()) -> Array:
	if id == "":
		var all := [0, 0, 0]
		for g: Grp in gs:
			if not g.here and away.is_valid() and away.call(g.id):
				continue  # (one that can't come this flight: StoryEvents._kept_away)
			all[0] += g.room
			all[1] += g.down
			all[2] += g.escaped
		return all
	for g: Grp in gs:
		if g.id == id:
			return [g.room, g.down, g.escaped]
	return []


## Is one of a group's machines within r of p (flat)?
func near(id: String, p: Vector3, r: float) -> bool:
	for g: Grp in gs:
		if g.id == id:
			return (_of(g) if _host else puppets.filter(func(w): return is_instance_valid(w) and w.alive and g.has(int(w.slot)))).any(func(w):
				return Vector2(w.pos.x - p.x, w.pos.z - p.z).length() < r)
	return false


## A group's machines still on the field.
func _of(g: Grp) -> Array:
	return hostiles.filter(func(w): return is_instance_valid(w) and w.alive and st[w.get_instance_id()]["g"] == g and not bool(st[w.get_instance_id()].get("gone", false)))


func _grp(slot: int) -> Grp:
	for g: Grp in gs:
		if g.has(slot):
			return g
	return gs[0]


## The point a machine of theirs flies behind (Story.leader_for).
func lead_of(slot: int):
	return _grp(slot).lead


func _exit_tree() -> void:
	if live == self:
		live = null


## n more of them at `at`, facing `face`, in formation off the first (their own lead).
func _spawn(n: int, at: Vector3, face: float, classes: Array, offs: Array, tag: String, g: Grp) -> void:
	var b := Basis(Vector3.UP, face)
	var liv := TsfFit.fitted(Livery.normalize(LIVERY.duplicate(true)), g.c)
	for i in n:
		if g.n >= g.room:
			break
		var slot := g.slot0 + g.n
		var k := slot - SLOT0
		var off := Vector3(float(offs[i][0]), 0, float(offs[i][1])) if i < offs.size() else Vector3((-1.0 if i % 2 == 0 else 1.0) * 45.0 * float(i / 2 + 1), 0, 35.0 * float(i / 2 + 1))
		var p := at + b * off
		p.y = Terrain.height(p.x, p.z)
		var wm := Wingman.new()
		wm.slot = slot
		wm.hostile = true
		wm.died.connect(_on_died.bind(wm))
		wm.setup("X%d" % (k + 1), off, p, COL, liv)
		wm.yaw = face
		wm.label = "UNKNOWN"
		var cl := String(classes[mini(i, classes.size() - 1)]).to_upper()
		if cl in PilotRanks.ids():
			wm.set_skill(PilotRanks.skill(cl))
			wm.pilot_class = cl
		wm.story_park = g.parked
		if g.own:
			TsfFit.toughen(wm, g.c)
		m.world_root.add_child(wm)
		Game.wing.append(wm)
		m.hud.names[slot] = ["", "UNKNOWN"]  # (no number over their marks)
		hostiles.append(wm)
		st[wm.get_instance_id()] = {"side": "B", "w": wm, "cls": cl, "tag": tag, "g": g, "lead": g.n == 0, "think": randf_range(0.0, 2.0), "cool": randf_range(0.5, 2.0), "burst": 0}
		g.n += 1
		g.total += 1
		total += 1


func _on_died(_slot: int, why: String, wm: Wingman) -> void:
	down += 1
	var e: Dictionary = st.get(wm.get_instance_id(), {})
	e["out"] = true
	var g: Grp = e["g"]
	g.down += 1
	_tlog("TSFFIGHT %.1f %s down (%s): %d of %d down, %d escaped" % [m.mission_t, wm.callsign, why, down, total, escaped])
	if _host:
		Net.send_died(wm.slot, why)  # (the guests' puppet of it goes down too)
		var kill_ids := ["st_ic_01_kill", "st_ic_03_kill", "st_ic_02_kill"]
		if own:
			pass  # (INTERCEPT's own pilots and hostiles say those)
		elif down <= kill_ids.size():
			_say(kill_ids[down - 1])
		elif down == 1 + kill_ids.size():
			_say("st_ic_hx_lost")
	if not g.breaking and _host and g.engaged and bool(g.c.get("break", true)) and (float(g.down) / maxf(float(g.total), 1.0) >= BREAK_AT or bool(e.get("lead", false))):
		_break(g)


# --- what the story asks ---

func cue(c: Array) -> bool:
	match String(c[1]):
		"tsf_engage":
			_engage(gs[0])
		"tsf_break":
			_break(gs[0])
		"tsf_runner":
			_runner()
		"tsf_more":
			if _host:
				var at: Vector3
				if String(c[3]) == "flank":  # (off to one side of you, over the horizon)
					var a := randf() * TAU
					at = m.player.pos + Vector3(sin(a), 0, cos(a)) * 2600.0
					at.y = Terrain.height(at.x, at.z)
				else:
					at = s.pt(c[3])
				var to: Vector3 = m.player.pos - at
				var n0 := hostiles.size()
				_spawn(int(c[2]), at, atan2(-to.x, -to.z), [String(c[4]) if c.size() > 4 else "VETERAN"], [], "more", gs[0])
				for k in range(n0, hostiles.size()):
					_enlist(hostiles[k])
				_tlog("TSFFIGHT %.1f %d more at (%.0f, %.0f)" % [m.mission_t, hostiles.size() - n0, at.x, at.z])
		"tsf_calloff":
			for w in hostiles.duplicate():
				if is_instance_valid(w) and w.alive and bool(st[w.get_instance_id()].get("fleeing", false)):
					_gone(w)
		_:
			return false
	return true


func until(u: Dictionary, to: String) -> String:
	if u.has("tsf_contact") and _contact_d() <= float(u["tsf_contact"]):
		return to
	if u.has("tsf_left") and left() <= int(u["tsf_left"]):
		return String(u.get("tsf_left_to", to))
	if u.has("tsf_down") and total > 0 and float(down) / float(total) >= float(u["tsf_down"]):
		return to
	if u.has("tsf_gone") and total > 0 and left() == 0:
		return String(u.get("tsf_gone_to", to)) if escaped > 0 else to
	if u.has("tsf_breaking") and breaking:
		return String(u["tsf_breaking"]) if u["tsf_breaking"] is String else to
	if u.has("tsf_escaped") and escaped >= int(u["tsf_escaped"]):
		return String(u.get("tsf_escaped_to", to))
	return ""


## Still on the field: alive and not escaped.
func left() -> int:
	var n := 0
	for w in hostiles:
		if is_instance_valid(w) and w.alive and not bool(st[w.get_instance_id()].get("gone", false)):
			n += 1
	return n


func _contact_d() -> float:
	var best := INF
	for w in hostiles:
		if not is_instance_valid(w) or not w.alive:
			continue
		for o in _ours():
			best = minf(best, (o.pos as Vector3).distance_to(w.pos))
	return best


func _engage(g: Grp) -> void:
	if g.engaged:
		return
	g.engaged = true
	engaged = true
	g.lead.noe = false
	g.lost_t = 0.0
	for w in hostiles:
		if is_instance_valid(w) and st[w.get_instance_id()]["g"] == g and (not own or w.alive):
			w.story_park = false
			_enlist(w)
	if own:
		_muster_t = 0.0  # (ours within reach of them: _muster)
	else:
		for o in _ours():
			if o is Wingman:
				_enlist(o)
	_tlog("TSFFIGHT %.1f ENGAGE%s: %d of theirs, %d of ours" % [m.mission_t, " " + g.id if own else "", left() if not own else _of(g).size(), _ours().size()])


## (a mission maker's groups, each second) Who of ours fights them: any AI machine with a group in a fight in reach; the rest, and all of
## them once it's over, back to what they were doing. And a group nobody of ours is near any more goes back to its own orders.
func _muster() -> void:
	var foes: Array = []
	var any := false
	for g: Grp in gs:
		if not g.here:
			continue
		var of := _of(g)
		any = any or not of.is_empty()
		if g.engaged and not of.is_empty():
			var near := INF
			for w in of:
				if not _off(w):
					foes.append(w)
				for o in _ours():
					near = minf(near, (o.pos as Vector3).distance_to(w.pos))
			g.lost_t = g.lost_t + 1.0 if near > LOSE_R and not g.breaking else 0.0
			if g.lost_t >= LOSE_S:
				_stand_down(g, of)
	for o in _ours():
		if not o is Wingman:
			continue
		var d := INF
		for w in foes:
			d = minf(d, (o.pos as Vector3).distance_to(w.pos))
		var e: Dictionary = st.get(o.get_instance_id(), {})
		if e.is_empty() and d < JOIN_R:
			_enlist(o)
		elif not e.is_empty() and d > LEAVE_R:
			_release(o)
			st.erase(o.get_instance_id())
	engaged = gs.any(func(g): return g.engaged)
	if not any:
		live = null  # (none of them left on the field: a reserve sets it again)
		_press.clear()
		for id in st.keys():
			if not is_instance_valid(st[id]["w"]) or String(st[id]["side"]) == "A":
				st.erase(id)


## One that's running, and too far off for the AI to follow.
func _off(w) -> bool:
	return own and w is Wingman and bool(st.get(w.get_instance_id(), {}).get("fleeing", false)) and (w.pos as Vector3).distance_to(m.player.pos) > CHASE_R


## A machine back from the fight to its own flying (behind its lead, its guns on the BETA).
func _release(w: Wingman) -> void:
	if w.puppet == air:
		w.puppet = null
	w.story_post = Vector3.INF
	w.hold_fire = false


## Nobody to fight any more: its lead picks up from where they are, back to its place, its patrol or its route.
func _stand_down(g: Grp, of: Array) -> void:
	g.engaged = false
	var c := Vector3.ZERO
	for w in of:
		c += w.pos
		var e: Dictionary = st[w.get_instance_id()]
		e["fight"] = false
		e.erase("style")
		e.erase("seen")
		_release(w)
	c /= of.size()
	g.lead.pos = Vector3(c.x, Terrain.height(c.x, c.z) + g.lead.agl, c.z)
	g.lead.noe = true
	if g.orders == "hold":
		g.parked = false
		g.route = [g.home]
		g.ri = 0
	LogBatch.out("TSFFIGHT %.1f %s has lost you: back to its orders (%s)" % [m.mission_t, g.id, g.orders])


func _enlist(w: Wingman) -> void:
	var id := w.get_instance_id()
	if not st.has(id):
		st[id] = {"side": "A", "w": w, "cls": String(w.pilot_class), "think": randf_range(0.0, 1.5), "cool": randf_range(0.5, 1.5), "burst": 0}
	st[id]["fight"] = true
	w.story_park = false


## The flight's machines (side A): you, and the AI and human wingmen (not another flight's, not theirs).
func _ours() -> Array:
	var out: Array = []
	if m.player != null and m.player.alive and m.player.phase == "mech" and not _watch:
		out.append(m.player)
	for w in Game.wing:
		if w.alive and w.phase == "mech" and not is_hostile(w) and (not OtherWing.owns(int(w.slot)) or (own and OpFlights.owns(int(w.slot)))):
			out.append(w)
	return out


func _break(g: Grp) -> void:
	if g.breaking:
		return
	g.breaking = true
	breaking = true
	if own and not g.flee.is_finite():
		g.flee = _way_out(g)
	_tlog("TSFFIGHT %.1f BREAK%s: %d left run for (%.0f, %.0f)" % [m.mission_t, " " + g.id if own else "", left() if not own else _of(g).size(), g.flee.x, g.flee.z])
	for w in hostiles:
		if is_instance_valid(w) and w.alive and st[w.get_instance_id()]["g"] == g:
			_flee_one(w)
	if _host and not own:
		_say("st_ic_hx_break")


## Where a group runs with no place of its own to run to: FLEE_M off, the way that ends furthest from ours and still on the map.
func _way_out(g: Grp) -> Vector3:
	var of := _of(g)
	var c: Vector3 = g.lead.pos
	if not of.is_empty():
		c = Vector3.ZERO
		for w in of:
			c += w.pos
		c /= of.size()
	var best := c
	var bs := -INF
	var ours := _ours()
	for k in 16:
		var a := TAU * k / 16.0
		var q := c + Vector3(sin(a), 0, cos(a)) * FLEE_M
		q.x = clampf(q.x, -Terrain.HALF + 1500.0, Terrain.HALF - 1500.0)
		q.z = clampf(q.z, -Terrain.HALF + 1500.0, Terrain.HALF - 1500.0)
		var sc := Vector2(q.x - c.x, q.z - c.z).length()
		var near := INF
		for o in ours:
			near = minf(near, Vector2(o.pos.x - q.x, o.pos.z - q.z).length())
		sc += minf(near, 12000.0)
		if sc > bs:
			bs = sc
			best = q
	return best


func _runner() -> void:
	for w in hostiles:
		if is_instance_valid(w) and w.alive and bool(st[w.get_instance_id()].get("lead", false)):
			_flee_one(w)
			_tlog("TSFFIGHT %.1f the runner: %s alone for the coast" % [m.mission_t, w.callsign])
			return


func _flee_one(w: Wingman) -> void:
	var e: Dictionary = st[w.get_instance_id()]
	e["fleeing"] = true
	e["fight"] = false
	w.story_post = Vector3.INF
	w.hold_fire = false
	if _style != "ground" and _can_fly(w):
		_set_style(w, e, "air")  # (a chase: flat out for the coast)


func _gone(w: Wingman) -> void:
	st[w.get_instance_id()]["gone"] = true
	(st[w.get_instance_id()]["g"] as Grp).escaped += 1
	escaped += 1
	_tlog("TSFFIGHT %.1f %s escaped (%d escaped)" % [m.mission_t, w.callsign, escaped])
	if _host:
		Net.send_sortie_ev("tsf", {"gone": int(w.slot)})
	Game.wing.erase(w)
	w.queue_free()


# --- every tick (host) ---

func tick(dt: float) -> void:
	if not _host:
		_guest_tick(dt)
		return
	if own and live != self:
		return  # (none of them on the field)
	for g: Grp in gs:
		if own and not g.here:
			continue
		_lead_tick(g, dt)
		if not g.engaged:
			_watch_for_contact(g, dt)
	for e in st.values():
		if not is_instance_valid(e["w"]) or bool(e.get("gone", false)):
			continue  # (escaped: freed)
		var w: Wingman = e["w"]
		if not w.alive:
			continue
		if bool(e.get("fleeing", false)):
			_flee_tick(w, e)
		elif engaged and bool(e.get("fight", false)):
			_ai(w, e, dt)
	if own:
		_muster_t -= dt
		if _muster_t <= 0.0:
			_muster_t = 1.0
			_muster()
	elif engaged:
		for o in _ours():
			if o is Wingman and not st.has(o.get_instance_id()):
				_enlist(o)  # (a reinforcement, a wingman back in the fight)
	_log_t -= dt
	if _log and _log_t <= 0.0:
		_log_t = 10.0
		_tlog("TSFFIGHT %.0f %s: left %d, down %d, escaped %d, contact %.0f m, rounds ours %d (%d hit) theirs %d (%d hit), dash chains ours %d theirs %d, held fire (s) ours %s theirs %s | %s" % [m.mission_t, "fight" if engaged else "route", left(), down, escaped, _contact_d(),
			int(shots["A"]), int(hits["A"]), int(shots["B"]), int(hits["B"]), int(_dashes["A"]), int(_dashes["B"]), _blk_text("A"), _blk_text("B"),
			"  ".join(st.values().filter(func(x): return is_instance_valid(x["w"]) and x["w"].alive).map(func(x): return "%s %s %s %.0f%%%s" % [x["w"].callsign, x["side"], ("AIR:%s" % String(x.get("air", {}).get("st", "?"))) if String(x.get("style", "")) == "air" else x.get("mode", "-"),
				float(x["w"].parts["torso"]) * 100.0 / float(PilotMech.PART_MAX["torso"]), " %.0fkmh" % (Vector2(x["w"].vel.x, x["w"].vel.z).length() * 3.6) if String(x.get("style", "")) == "air" else ""]))])


## Their own lead along the route, until the fight (their machines follow it in formation, as any wing does).
func _lead_tick(g: Grp, dt: float) -> void:
	if not g.going and _contact_d() < g.go_r:
		g.going = true
		_tlog("TSFFIGHT %.1f they've seen you coming: on their way" % m.mission_t)
	var lead: Story.Lead = g.lead
	if g.orders == "attack" and not g.engaged:
		_come_on(g)
	if g.engaged or g.parked or not g.going or g.route.is_empty() or g.ri >= g.route.size():
		lead.vel = Vector3.ZERO
		if not g.engaged and g.going and not g.route.is_empty() and g.ri >= g.route.size() and bool(g.c.get("escape_at_end", false)):
			for w in _of(g):
				_gone(w)  # (through the passes before anyone caught them: gone)
		return
	var to: Vector3 = g.route[g.ri] - lead.pos
	to.y = 0.0
	if to.length() < 120.0:
		g.ri += 1
		if g.orders == "patrol":
			g.ri = g.ri % g.route.size()
		elif g.orders == "hold":
			_land(g)  # (back at its place)
		return
	var v := to.normalized() * g.speed
	lead.vel = v
	lead.pos += v * dt
	lead.pos.y = Terrain.height(lead.pos.x, lead.pos.z) + lead.agl
	lead.yaw = lerp_angle(lead.yaw, atan2(-v.x, -v.z), minf(dt * 1.5, 1.0))


## One of ours close and in sight of one of theirs: they open up (the story's challenge comes first when it's quick enough).
func _watch_for_contact(g: Grp, dt: float) -> void:
	if not bool(g.c.get("auto_engage", true)):
		return
	if own:
		g.look_t -= dt
		if g.look_t > 0.0:
			return
		g.look_t = 0.25
	for w in hostiles:
		if not is_instance_valid(w) or not w.alive or st[w.get_instance_id()]["g"] != g:
			continue
		for o in _ours():
			var d: float = (o.pos as Vector3).distance_to(w.pos)
			if d < float(g.c.get("engage_r", ENGAGE_R)) and Wingman.los_exact(w.pos + Vector3(0, 12, 0), (o.pos as Vector3) + Vector3(0, 9, 0)):
				_engage(g)
				return


## ATTACK: its lead makes for the nearest of ours, wherever they've got to.
func _come_on(g: Grp) -> void:
	var best := Vector3.INF
	var bd := INF
	for o in _ours():
		var d: float = (o.pos as Vector3).distance_to(g.lead.pos)
		if d < bd:
			bd = d
			best = o.pos
	g.ri = 0
	g.route = [best] if best.is_finite() else []
	if bd < 400.0:
		_engage(g)  # (on top of you, whatever's in the way)


## Down at its place again, landed.
func _land(g: Grp) -> void:
	g.parked = true
	g.route = []
	g.lead.noe = false
	g.lead.vel = Vector3.ZERO
	g.lead.pos.y = Terrain.height(g.lead.pos.x, g.lead.pos.z)
	for w in _of(g):
		w.story_park = true


func _flee_tick(w: Wingman, e: Dictionary) -> void:
	var goal := flee_point(w)
	w.story_post = Vector3(goal.x, Terrain.height(goal.x, goal.z), goal.z)
	var to := goal - w.pos
	w.story_face = atan2(-to.x, -to.z)
	w.hold_fire = true
	var near := INF
	for o in _ours():
		near = minf(near, (o.pos as Vector3).distance_to(w.pos))
	if String(e.get("style", "")) == "air":
		if String(e.get("style", "")) == "air" and not _can_fly(w):
			_set_style(w, e, "ground")
		e["think"] = float(e.get("think", 0.0)) - get_physics_process_delta_time()
		if float(e["think"]) <= 0.0:
			e["think"] = THINK
			air.plan(w, e, null, goal, false)
	# (cornered: it fights back)
	elif near < 200.0:
		e["fight"] = true
		_ai(w, e, THINK)
		e["fight"] = false
	if near > ESCAPE_R or Vector2(to.x, to.z).length() < 150.0:
		_gone(w)


# --- the cat and mouse (SimBout's, on open ground) ---

func _side_of(e: Dictionary) -> String:
	return String(e["side"])


func _foes(side: String) -> Array:
	if side == "B":
		return _ours()
	if not _host:
		return puppets.filter(func(p): return is_instance_valid(p) and p.alive and p.phase == "mech")
	return hostiles.filter(func(w): return is_instance_valid(w) and w.alive and w.phase == "mech" and not bool(st[w.get_instance_id()].get("gone", false)))


func _sees(a: Vector3, b: Vector3) -> bool:
	return Wingman.los_exact(a + Vector3(0, 12, 0), b + Vector3(0, 9, 0))


func _ai(w: Wingman, e: Dictionary, dt: float) -> void:
	if w.downed:
		return
	e["think"] = float(e["think"]) - dt
	if float(e["think"]) <= 0.0:
		e["think"] = THINK
		_look(w, e)
		_style_think(w, e)
		if String(e.get("style", "ground")) == "air":
			var tg = e.get("seen", null)
			var sees: bool = tg != null and is_instance_valid(tg)
			air.plan(w, e, tg if sees else _known_foe(w, e), tg.pos if sees else _known(w, e), sees)
		else:
			_think(w, e)
	e["cool"] = float(e["cool"]) - dt
	if String(e.get("style", "")) != "air" and locked(e) and int(e.get("hitc", 0)) >= LOCK_HITS and _style != "ground" and _can_fly(w):
		_set_style(w, e, "air")  # (pinned under fire on its feet: up and out, dashing)
		air.plan(w, e, null, w.pos - Basis(Vector3.UP, w.yaw).z * 300.0, false)
		air.dash_chain(w, e["air"], String(e.get("cls", "VETERAN")))
	var tgt = e.get("seen", null)
	w.hold_fire = tgt != null  # (nothing of theirs in sight: its own guns on the BETA as usual)
	if tgt == null or not is_instance_valid(tgt) or not tgt.alive:
		return
	var tvel: Vector3 = tgt.vel
	if e.get("tv_for", null) != tgt:
		e["tv_for"] = tgt
		e["tv_est"] = Vector3.ZERO  # (a new one: no idea yet which way it's going)
	e["tv_est"] = (e["tv_est"] as Vector3).lerp(tvel, minf(dt * float(TRACK.get(String(e.get("cls", "VETERAN")), 3.5)), 1.0))
	if e.get("sighted", null) != tgt:
		var old = e.get("sighted", null)
		var swing := PI
		if old != null and is_instance_valid(old):
			swing = ((old.pos as Vector3) - w.pos).normalized().angle_to(((tgt.pos as Vector3) - w.pos).normalized())
		e["sighted"] = tgt  # (a new target: a moment to bring the guns round before the first round; next to the last one, none)
		if swing > deg_to_rad(25.0):
			e["react"] = float(REACT.get(String(e.get("cls", "VETERAN")), 0.7)) * randf_range(0.8, 1.3)
	e["react"] = float(e.get("react", 0.0)) - dt
	if float(e["react"]) > 0.0:
		_held(e, "react", dt)
		return
	var tp: Vector3 = tgt.pos
	var d := w.pos.distance_to(tp)
	var flying := String(e.get("style", "")) == "air"
	if flying and not air.bears(w, tp):
		_held(e, "arc", dt)
		return  # (in a pass its guns bear off the nose only)
	if tgt == m.player and _side_of(e) == "B" and not _press_ok(w, e):
		_held(e, "slot", dt)
		return
	if d >= FIRE_R:
		_held(e, "range", dt)
	elif not flying and String(e.get("mode", "hunt")) != "strike" and d >= CLOSE_FIRE:
		_held(e, "moving", dt)
	elif float(e["cool"]) <= 0.0:
		_fire(w, e, tgt, tp, d)


func _look(w: Wingman, e: Dictionary) -> void:
	if not e.has("intel"):
		e["intel"] = {}
	var fwd := -Basis(Vector3.UP, w.yaw).z
	var best = null
	var bd := INF
	for o in _foes(_side_of(e)):
		if own and _off(o):
			continue
		var q: Vector3 = o.pos
		var to := Vector3(q.x - w.pos.x, 0.0, q.z - w.pos.z)
		var d := to.length()
		if d > VIEW_R or (d > VIEW_NEAR and fwd.dot(to / maxf(d, 0.1)) < VIEW_COS) or not _sees(w.pos, q):
			continue
		e["intel"][o.get_instance_id()] = [q, m.mission_t, o]
		_call(w, e, o, q)
		var sc := d * (0.5 + 0.5 * _health(o)) - (FOCUS_M if _mates_on(e, o) else 0.0)  # (FOCUS: the hurt one, the one a mate is on)
		if o == e.get("seen", null):
			sc -= STICK_M  # (the one it's on: kept unless another's clearly better)
		if sc < bd:
			bd = sc
			best = o
	e["seen"] = best


## How whole a machine is (0..1): its torso (a guest's machine on the host: 1, its parts aren't known here).
func _health(o) -> float:
	var parts = o.get("parts")
	if parts is Dictionary and parts.has("torso"):
		return clampf(float(parts["torso"]) / float(PilotMech.PART_MAX["torso"]), 0.0, 1.0)
	return 1.0


## Is a teammate of this machine already shooting at o?
func _mates_on(e: Dictionary, o) -> bool:
	for x in st.values():
		if x != e and String(x["side"]) == _side_of(e) and x.get("seen", null) == o:
			return true
	return false


func _call(w: Wingman, e: Dictionary, o, q: Vector3) -> void:
	if m.mission_t - float(e.get("call_t", -99.0)) < 3.0:
		return
	e["call_t"] = m.mission_t
	for x in st.values():
		if x == e or String(x["side"]) != _side_of(e) or not is_instance_valid(x["w"]) or not x["w"].alive:
			continue
		var i: Dictionary = x.get("intel", {})
		var id: int = o.get_instance_id()
		if not i.has(id) or m.mission_t - float(i[id][1]) > 1.0:
			i[id] = [q + Vector3(randf_range(-CALL_ERR, CALL_ERR), 0, randf_range(-CALL_ERR, CALL_ERR)), m.mission_t, o]
			x["intel"] = i
	if _side_of(e) == "A" and Game.radio != null:
		var mine := w.pos.distance_to(m.player.pos) < 900.0
		if mine and not _said.has("flank_%s" % w.callsign) and randf() < 0.35:
			_said["flank_%s" % w.callsign] = true
			var id_ := "st_ic_%s_flank" % String(w.callsign)
			if Game.radio.EVENTS.has(id_):
				_say(id_)


func _heard(w: Wingman, from: Vector3, who) -> void:
	var e: Dictionary = st.get(w.get_instance_id(), {})
	if e.is_empty() or who == null:
		return
	if own and w.hostile and not (e["g"] as Grp).engaged:
		_engage(e["g"])  # (shot at from further than they look)
	var i: Dictionary = e.get("intel", {})
	i[who.get_instance_id()] = [from + Vector3(randf_range(-SHOT_ERR, SHOT_ERR), 0, randf_range(-SHOT_ERR, SHOT_ERR)), m.mission_t, who]
	e["intel"] = i
	e["hit_t"] = m.mission_t
	if m.mission_t - float(e.get("hitw", -99.0)) > LOCK_WIN:
		e["hitw"] = m.mission_t
		e["hitc"] = 0
	e["hitc"] = int(e.get("hitc", 0)) + 1
	if String(e.get("mode", "hunt")) in ["hunt", "sneak"] and randf() < 0.5:
		_set_mode(e, "break", randf_range(BREAK_S.x, BREAK_S.y))


func _known(w: Wingman, e: Dictionary) -> Vector3:
	var best := Vector3.INF
	var bs := INF
	var i: Dictionary = e.get("intel", {})
	for k in i:
		var o = i[k][2]
		var age: float = m.mission_t - float(i[k][1])
		if age > KNOWN_S or not is_instance_valid(o) or not o.alive:
			continue
		var sc: float = (i[k][0] as Vector3).distance_to(w.pos) + age * 30.0
		if sc < bs:
			bs = sc
			best = i[k][0]
	if best.is_finite():
		return best
	var fs := _foes(_side_of(e))  # (nothing known: toward the nearest, roughly: a fight this size finds itself)
	var nd := INF
	for o in fs:
		var d: float = (o.pos as Vector3).distance_to(w.pos)
		if d < nd:
			nd = d
			best = (o.pos as Vector3) + Vector3(randf_range(-250, 250), 0, randf_range(-250, 250))
	return best if best.is_finite() else w.pos


func _set_mode(e: Dictionary, mode: String, t: float) -> void:
	e["mode"] = mode
	e["mode_t"] = t
	e["spot_t"] = 0.0


func _think(w: Wingman, e: Dictionary) -> void:
	var tgt = e.get("seen", null)
	var sees: bool = tgt != null
	var tp: Vector3 = tgt.pos if sees else _known(w, e)
	var mode := String(e.get("mode", "hunt"))
	e["mode_t"] = float(e.get("mode_t", 0.0)) - THINK
	var t := float(e["mode_t"])
	match mode:
		"hunt", "sneak":
			if sees:
				e["struck_at"] = w.pos
				_set_mode(e, "strike", randf_range(STRIKE_S.x, STRIKE_S.y))
			elif mode == "sneak" and t <= 0.0:
				_set_mode(e, "hunt", 0.0)
		"strike":
			if t <= 0.0:
				if randf() < 0.45 or m.mission_t - float(e.get("hit_t", -99.0)) < 4.0:
					_set_mode(e, "break", randf_range(BREAK_S.x, BREAK_S.y))  # (under fire, or as often as not: out of sight a moment)
				else:
					_set_mode(e, "strike", randf_range(STRIKE_S.x, STRIKE_S.y))  # (a new firing spot, still in the open)
		"break":
			if t <= 0.0:
				_set_mode(e, "sneak", SNEAK_S)
	e["spot_t"] = float(e.get("spot_t", 0.0)) - THINK
	var spot: Vector3 = e.get("spot", Vector3.INF)
	if float(e["spot_t"]) <= 0.0 or not spot.is_finite() or Vector2(spot.x - w.pos.x, spot.z - w.pos.z).length() < 30.0:
		spot = _pick_spot(w, e, tp)
		e["spot"] = spot
		e["spot_t"] = randf_range(SPOT_S.x, SPOT_S.y)
	var to := Vector3(spot.x - w.pos.x, 0.0, spot.z - w.pos.z)
	if sees and to.length() > 40.0:
		spot += to.normalized().cross(Vector3.UP) * sin(m.mission_t * 1.4 + float(e.get("phase", 0.0))) * WEAVE
	w.story_post = Vector3(spot.x, Terrain.height(spot.x, spot.z), spot.z)
	var look := (tp - w.pos) if sees else to
	if Vector2(look.x, look.z).length() > 1.0:
		w.story_face = atan2(-look.x, -look.z)


## Where to be next, by what it's up to: a line of fire at its range (strike), out of sight and further off (break), a line of
## fire from somewhere new (sneak), toward the last word (hunt). Candidates on a ring round the target and round itself; never
## bunched with its own side; never down a cliff.
func _pick_spot(w: Wingman, e: Dictionary, tp: Vector3) -> Vector3:
	if not e.has("phase"):
		e["phase"] = randf() * TAU
	var mode := String(e.get("mode", "hunt"))
	var from: Vector3 = e.get("struck_at", w.pos)
	var dt_ := w.pos.distance_to(tp)
	var cands: Array = []
	var base_a := atan2(w.pos.x - tp.x, w.pos.z - tp.z)
	for k in 8:
		var a := base_a + (float(k) - 3.5) * 0.35
		var r := randf_range(WANT_R.x, WANT_R.y) * (1.4 if mode == "break" else 1.0)
		cands.append(tp + Vector3(sin(a) * r, 0, cos(a) * r))
	for k in 4:
		var a2 := float(k) * PI * 0.5 + randf() * 0.6
		cands.append(w.pos + Vector3(sin(a2), 0, cos(a2)) * randf_range(80.0, 180.0))
	var best := w.pos
	var bs := -INF
	var h0 := Terrain.height(w.pos.x, w.pos.z)
	for q: Vector3 in cands:
		q.y = Terrain.height(q.x, q.z)
		if absf(q.y - h0) > 90.0:
			continue
		var dq := q.distance_to(tp)
		var see := _sees(q, tp)
		var sc := randf() * 0.6 - q.distance_to(w.pos) / 400.0
		match mode:
			"strike":
				sc += (1.5 if see else 0.0) - absf(dq - clampf(dq, WANT_R.x, WANT_R.y)) / 120.0
			"break":
				sc += (3.0 if not see else 0.0) + clampf((dq - dt_) / 150.0, -1.0, 1.0)
			"sneak":
				sc += (1.6 if see else 0.0) + clampf(q.distance_to(from) / 200.0, 0.0, 2.0) - absf(dq - clampf(dq, WANT_R.x, WANT_R.y * 1.3)) / 150.0
			_:
				sc -= absf(dq - clampf(dq, WANT_R.x, WANT_R.y)) / 100.0
		for x in st.values():
			if x != e and String(x["side"]) == _side_of(e) and (x.get("spot", Vector3.INF) as Vector3).distance_to(q) < 110.0:
				sc -= 1.0
		if sc > bs:
			bs = sc
			best = q
	return best


func _fire(w: Wingman, e: Dictionary, tgt, tp: Vector3, d: float) -> void:
	var i := 0 if int(e["burst"]) % 2 == 0 else 1
	if not _can_fire(w, i):
		i = 1 - i
		if not _can_fire(w, i):
			e["cool"] = 1.0  # (no arm, no gun or an empty magazine: its own reload runs as ever, Wingman._tick_reloads)
			_held(e, "guns", 1.0)
			return
	w.ammo["rifle"][i] = int(w.ammo["rifle"][i]) - 1
	var from: Vector3 = w.pos + Basis(Vector3.UP, w.yaw) * Vector3(-5.5 if i == 0 else 5.5, 11.0, -6.0)
	if w.model != null and w.model.is_inside_tree():
		from = w.model.rifle_muzzle(i) + Game.origin
		w.model.fire_rifle(i, true)
	if int(e["burst"]) == 0:
		var spr := 1.0 - float(STYLE_CLS.get(String(e.get("cls", "VETERAN")), 0.0))  # (the better pilots hold the hull)
		e["aim"] = Vector2(randf_range(-3.0, 3.0) * spr, 10.0 + randf_range(-4.5, 4.0) * spr)  # (a burst at the hull, limbs too as it wanders)
		var le := float(LEAD_ERR.get(String(e.get("cls", "VETERAN")), 0.28))
		e["lead_k"] = 1.0 + randf_range(-le, le)  # (this burst's lead: a little short or long of the right one)
	var off: Vector2 = e["aim"]
	var tv: Vector3 = tgt.vel
	var tv_est: Vector3 = e.get("tv_est", tv)
	var aim := tp + (tp - w.pos).normalized().cross(Vector3.UP) * off.x + Vector3(0, off.y, 0) + tv_est * (d / Weapons.BULLET_SPEED) * float(e.get("lead_k", 1.0))
	if tgt == m.player:
		e["fire_me"] = m.mission_t  # (rounds on their way at the player: the HUD's UNDER FIRE)
	var te: Dictionary = st.get(tgt.get_instance_id(), {})
	if not te.is_empty():
		te["shot_at"] = m.mission_t  # (it's being shot at: LOCKED ON, with a hit)
	var spread := float(SPREAD.get(String(e.get("cls", "VETERAN")), 0.024)) * (1.0 + clampf(Vector2(w.vel.x, w.vel.z).length() / 60.0, 0.0, 1.0) * float(MOVE_PEN.get(String(e.get("cls", "VETERAN")), 0.6)))
	var los_d := (tp - w.pos).normalized()
	var across: Vector3 = tv - los_d * tv.dot(los_d)
	spread *= 1.0 + clampf(across.length() / DODGE_V, 0.0, 1.0)  # (it dashes across the line: harder to hit)
	var dir := ((aim - from).normalized() + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * spread).normalized()
	var col := Color(1.0, 0.45, 0.3, 0.5) if _side_of(e) == "B" else Color(0, 0, 0, 0)
	var v := dir * Weapons.BULLET_SPEED + w.vel
	m.weapons._spawn(from, v, 1.0, 0.0, 1.0, false, w.slot, col, 2.8)
	Net.send_shot(w.slot, from, v, 1.0, 0.0)  # (the guests draw it: a copy, never judged there)
	shots[_side_of(e)] = int(shots[_side_of(e)]) + 1
	if Game.sfx:
		Game.sfx.play("rifle", -9.0, 0.08, from.distance_to(m.player.pos), 1.0, 300.0)
	e["burst"] = int(e["burst"]) + 1
	if int(e["burst"]) >= BURST:
		e["burst"] = 0
		e["cool"] = randf_range(BURST_GAP.x, BURST_GAP.y)
	else:
		e["cool"] = 1.0 / 14.0


func _can_fire(w: Wingman, i: int) -> bool:
	return float(w.parts["l_arm" if i == 0 else "r_arm"]) > 0.0 and not bool(w.gun_lost[i]) and int(w.ammo["rifle"][i]) > 0 and float(w._reload[i]) <= 0.0


# --- the rounds (Weapons._tracer_step: every round while this lives) ---

## A round's step from a to b: true if it struck a machine of the other side (done).
func step_round(t: Dictionary, a: Vector3, b: Vector3) -> bool:
	if float(t.get("dmg", 0.0)) <= 0.0:
		return false  # (another machine's round, drawn here: that machine judged it)
	var by := int(t.get("by", 0))
	var mine := bool(t.get("mine", false))
	var side := "A" if mine or not owns(by) else "B"
	var shooter = m.player if mine else _machine(by)
	var seg := a.distance_to(b)
	for o in _foes(side):
		if o == shooter:
			continue
		var q: Vector3 = o.pos
		var base := q + Vector3(0, Prologue.TSF_LO, 0)
		if Vector2(base.x - b.x, base.z - b.z).length() > seg + 30.0:
			continue
		var cp := Geometry3D.get_closest_points_between_segments(a, b, base, q + Vector3(0, Prologue.TSF_HI, 0))
		if (cp[0] as Vector3).distance_to(cp[1]) < NEAR_R:
			# (a round on it or close by: it is being shot at. The AI's fire says so itself (_fire); the PLAYER's never did,
			# so nothing the player shot at was ever LOCKED ON and none dashed: the Developer 2026-11-27, "more reactive")
			var oe: Dictionary = st.get(o.get_instance_id(), {})
			if not oe.is_empty():
				oe["shot_at"] = m.mission_t
		if (cp[0] as Vector3).distance_to(cp[1]) < HIT_R:
			hits[side] = int(hits[side]) + 1
			_round_on(o, shooter, cp[0], t)
			return true
	return false


func _machine(slot: int):
	for w in Game.wing:
		if int(w.slot) == slot:
			return w
	return null


func _round_on(o, shooter, at: Vector3, t: Dictionary) -> void:
	var from: Vector3 = t["start"]
	var dist := from.distance_to(at)
	var way := (at - from).normalized()
	var k := 1.0 - clampf((dist - RANGE_FULL) / (RANGE_NONE - RANGE_FULL), 0.0, 1.0)
	var mine := bool(t.get("mine", false))
	if randf() > k:
		_hit_fx(o, at, way, mine, true)
		return  # (spent: it glanced off)
	var dmg := DMG_ROUND * k * k * clampf(float(t.get("dmg", 1.0)), GUN_K.x, GUN_K.y)
	var part := _zone(o, at, way)
	if o != m.player:
		_hit_fx(o, at, way, mine, false)
	if not _host:
		if bool(t.get("mine", false)) and owns(int(o.slot)):
			_hitq.append([int(o.slot), part, snappedf(dmg, 0.01)])  # (to the host: it applies them)
		return
	if o is Wingman and o.hostile:
		_heard(o, from, shooter)
		o.take_damage(part, dmg, "tsf_round")
		if not o.alive:
			_credit(int(shooter.slot) if is_instance_valid(shooter) else 0)
		if mine and not o.alive and Game.swarm != null:
			Game.swarm.mark_kill_ms = Time.get_ticks_msec()  # (the reticle's kill mark)
	else:
		if o is Wingman:
			var e: Dictionary = st.get(o.get_instance_id(), {})
			if not e.is_empty():
				_heard(o, from, shooter)
		if o == m.player:
			ShieldBlock.round_way = -way  # (where it came from: the block faces the front)
		m._on_swarm_hit(int(o.slot), part, dmg, "tsf_round")
		if o == m.player:
			ShieldBlock.round_way = Vector3.ZERO
			if Time.get_ticks_msec() - ShieldBlock.round_blocked_ms > 2:
				_hit_fx(o, at, way, false, false)  # (through, or no shield up: on the hull)
			else:
				_sparks(at, way, 4)  # (off the shield: its own sound, ShieldBlock)
		if o == m.player and not _said.has("hit_me") and o.alive:
			_said["hit_me"] = true


## (the host) One of them shot down by a pilot: theirs, on the record of the sortie (a mission maker's pay: SortiePayout.compute_custom).
func _credit(slot: int) -> void:
	if own and slot > 0:
		Game.add_stat(slot, "tsf", 1.0)


## Which part a round at `at`, travelling `way`, lands on: by its height and side on the machine (SimBout's zones).
func _zone(o, at: Vector3, way: Vector3) -> String:
	var b := Basis(Vector3.UP, float(o.yaw)).inverse()
	var l: Vector3 = b * (at - (o.pos as Vector3))
	var wv: Vector3 = b * way
	var part := ""
	if absf(wv.x) > 0.7:
		var near := "l_" if wv.x > 0.0 else "r_"
		part = near + "leg" if l.y < 8.0 else (near + "arm" if randf() < 0.5 else "torso")
	else:
		var side := "l_" if l.x < 0.0 else "r_"
		if absf(l.x) > 3.0 and l.y > 5.0:
			part = side + "arm"
		else:
			part = side + "leg" if l.y < 8.0 else "torso"
	var parts = o.get("parts")
	if part != "torso" and parts is Dictionary and parts.has(part) and float(parts[part]) <= 0.0:
		part = "torso"
	return part


## A round on a machine, seen and heard (the Developer 2026-11-27: "bullet hits toa TSF need some kind of visual and audio
## feedback"; it was two sparks and no sound): a spray of sparks off the plate, the strike's sound where it landed (a
## ricochet when it glanced), HIT_FX_MS apart at most; on the player's own machine the hull's bang and a jolt; the player's
## own rounds mark the reticle (the HUD's hit mark, grey for a glance).
const HIT_FX_MS := 55
var _fx_ms := 0


func _hit_fx(o, at: Vector3, way: Vector3, mine: bool, glance: bool) -> void:
	_sparks(at, way, 2 if glance else 7)
	var now := Time.get_ticks_msec()
	if mine and Game.swarm != null:
		Game.swarm.mark_hit_ms = now
		Game.swarm.mark_glance = glance
		Game.swarm.mark_weak = false
	if Game.sfx == null or now - _fx_ms < HIT_FX_MS:
		return
	_fx_ms = now
	if o == m.player:
		Game.sfx.play_hull("ricochet" if glance else "tsf_hit", -6.0 if glance else 0.0, 0.12)
		if not glance:
			m.player.jolt.emit(0.3)
		return
	var d := at.distance_to(m.player.pos)
	if glance:
		Game.sfx.play("ricochet", -8.0 if mine else -12.0, 0.15, d, 1.0, 200.0)
	else:
		Game.sfx.play("tsf_hit", 1.0 if mine else -4.0, 0.12, d, 1.0, 260.0)


func _sparks(at: Vector3, way: Vector3, count: int) -> void:
	if Game.gore == null or at.distance_to(m.player.pos) > 600.0:
		return
	for _i in count:
		Game.gore.spark(at, (-way + Vector3(randf_range(-0.8, 0.8), randf_range(0.0, 0.9), randf_range(-0.8, 0.8))).normalized() * randf_range(15.0, 40.0))


## The guns' convergence on one of them under the reticle (Weapons._find_aim_point), else INF.
func aim_point(eye: Vector3, d: Vector3) -> Vector3:
	var best := Vector3.INF
	var bt := INF
	for w in hostiles + puppets:
		if not is_instance_valid(w) or not w.alive:
			continue
		var mid: Vector3 = w.pos + Vector3(0, 9.0, 0)
		var t := (mid - eye).dot(d)
		if t > 0.0 and t < bt and t < RANGE_NONE and (eye + d * t).distance_to(mid) < 9.0 + t * 0.01:
			bt = t
			best = eye + d * t
	return best


func _tlog(text: String) -> void:
	if _log:
		LogBatch.out(text)
	elif text.contains("setup") or text.contains("ENGAGE") or text.contains("BREAK"):
		print(text)


# --- multiplayer ---

## A line every machine hears: the host's radio, and the guests' through "tsf" {say}.
func _say(id: String, urgent := false) -> void:
	if not _host:
		return
	if Game.radio != null:
		Game.radio.event(id, true, urgent)
	Net.send_sortie_ev("tsf", {"say": id, "u": urgent})


## A guest: the first state of one of their slots makes its puppet (a "tsf_more" too: they're made as they come).
func _on_state(slot: int, data: PackedFloat32Array) -> void:
	if not owns(slot):
		return
	var here = _puppet(slot)
	if here != null:  # (they're no pilots of main.gd's `remotes`, so nobody else passes these on: a guest saw them stand where they first showed, 2026-12-23)
		if here.alive:
			here.receive(data)
		return
	var rp := RemotePilot.new()
	rp.setup(slot, COL, TsfFit.fitted(Livery.normalize(LIVERY.duplicate(true)), _grp(slot).c))
	rp.callsign = "X%d" % (slot - SLOT0 + 1)
	m.world_root.add_child(rp)
	Game.wing.append(rp)
	puppets.append(rp)
	m.hud.names[slot] = ["", "UNKNOWN"]
	rp.receive(data)
	live = self  # (a mission maker's: from the first of them here)
	total = maxi(total, puppets.size())
	_tlog("TSFFIGHT %.1f guest: puppet for slot %d (%d drawn)" % [m.mission_t, slot, puppets.size()])


func _near_puppet() -> float:
	var best := INF
	for p in puppets:
		if is_instance_valid(p):
			best = minf(best, (p.pos as Vector3).distance_to(m.player.pos))
	return best


func _puppet(slot: int):
	for p in puppets:
		if is_instance_valid(p) and int(p.slot) == slot:
			return p
	return null


func _on_pdied(slot: int, cause: String) -> void:
	var p = _puppet(slot)
	if p == null or not p.alive:
		return
	p.alive = false
	p.cause = cause
	down += 1
	_grp(slot).down += 1
	_last_of_them()
	_tlog("TSFFIGHT %.1f guest: slot %d down (%s)" % [m.mission_t, slot, cause])


## (a guest, a mission maker's groups) None of them left on the field: their rounds' test off, till more come.
func _last_of_them() -> void:
	if own and not puppets.any(func(p): return is_instance_valid(p) and p.alive):
		live = null


func _guest_tick(dt: float) -> void:
	if _gfire:
		_guest_fire_test(dt)
	_hit_t -= dt
	if _hit_t <= 0.0 and not _hitq.is_empty():
		_hit_t = HIT_EVERY
		_gsent += mini(_hitq.size(), HIT_CAP)
		Net.send_sortie_ev("tsf", {"h": _hitq.slice(0, HIT_CAP)})
		_hitq = _hitq.slice(HIT_CAP)
	_log_t -= dt
	if _log and _log_t <= 0.0:
		_log_t = 10.0
		_tlog("TSFFIGHT %.0f guest: %d drawn, %d alive, %d down, %d escaped; my hits sent %d (test rounds %d, hits %d, player %s near %.0f m)" % [m.mission_t, puppets.size(),
			puppets.filter(func(p): return is_instance_valid(p) and p.alive).size(), down, escaped, _gsent, _gshots, int(hits["A"]),
			"alive" if m.player.alive else "dead", _near_puppet()])


## (tests: --tsf-guest-fire) A guest's machine shooting at the nearest puppet in sight, 8 rounds a second: its own rounds, judged here.
func _guest_fire_test(dt: float) -> void:
	_gf_t -= dt
	if _gf_t > 0.0 or m.player == null or not m.player.alive:
		return
	_gf_t = 0.125
	var eye: Vector3 = m.player.pos + Vector3(0, 11.0, 0)
	var best = null
	var bd := 650.0
	for p in _foes("A"):
		var d: float = eye.distance_to(p.pos)
		if d < bd and _sees(m.player.pos, p.pos):
			bd = d
			best = p
	if best != null:
		var dir: Vector3 = ((best.pos as Vector3) + Vector3(0, 9.0, 0) - eye).normalized()
		m.weapons._spawn(eye, dir * Weapons.BULLET_SPEED, 1.0, 0.0, 1.0, true, Net.my_slot)
		_gshots += 1


func _on_net(kind: String, d: Dictionary, from_slot: int) -> void:
	if kind != "tsf":
		return
	if _host:
		if d.has("h") and from_slot != Net.my_slot:
			_guest_hits(d["h"], from_slot)
		return
	if d.has("say") and Game.radio != null:
		var id := String(d["say"])
		if id.begins_with("st_ic_") and id.length() < 48:
			Game.radio.event(id, true, bool(d.get("u", false)))
	if d.has("gone"):
		var p = _puppet(int(d["gone"]))
		if p != null:
			escaped += 1
			_grp(int(d["gone"])).escaped += 1
			puppets.erase(p)
			Game.wing.erase(p)
			p.queue_free()
			_last_of_them()


## The host: a guest's hits on them (its own rounds, judged on its screen). Untrusted: their slots only, known parts, the damage
## clamped to one round's, at most HIT_CAP a message and HIT_PER_S a second per guest.
func _guest_hits(h, from_slot: int) -> void:
	if not (h is Array):
		return
	var now: float = m.mission_t
	var b: Array = _gbudget.get(from_slot, [now, 0])
	if now - float(b[0]) >= 1.0:
		b = [now, 0]
	var shooter = _machine(from_slot)
	for x in (h as Array).slice(0, HIT_CAP):
		if int(b[1]) >= HIT_PER_S:
			break
		if not (x is Array) or (x as Array).size() < 3:
			continue
		var slot := int(x[0])
		var part := String(x[1])
		var dmg := float(x[2])
		if not owns(slot) or not part in PARTS or not is_finite(dmg):
			continue
		var o = _machine(slot)
		if not (o is Wingman) or not o.hostile or not o.alive:
			continue
		b[1] = int(b[1]) + 1
		hits["A"] = int(hits["A"]) + 1
		_gtaken += 1
		if _gtaken == 1 or _gtaken % 50 == 0:
			_tlog("TSFFIGHT %.1f host: %d hits from guests applied (slot %d on %s, %s)" % [m.mission_t, _gtaken, from_slot, o.callsign, part])
		if shooter != null:
			_heard(o, shooter.pos, shooter)
		o.take_damage(part, clampf(dmg, 0.0, DMG_ROUND * GUN_K.y), "tsf_round")
		if not o.alive:
			_credit(from_slot)
	_gbudget[from_slot] = b


# --- ground or air (scripts/tsf_air.gd) ---

## Every STYLE_EVERY s: which way it fights now. Its air score: the target flying or running, far, the ground open round it, a
## better pilot (and its own lean, fixed per machine); against: low propellant. Can't fly (jump units gone, downed): ground.
func _style_think(w: Wingman, e: Dictionary) -> void:
	e["style_t"] = float(e.get("style_t", 0.0)) - THINK
	var cur := String(e.get("style", ""))
	if cur != "" and float(e["style_t"]) > 0.0:
		return
	e["style_t"] = STYLE_EVERY
	var want := "ground"
	if _style == "air":
		want = "air" if _can_fly(w) else "ground"
	elif _style == "mix" and _can_fly(w):
		var sc := _air_score(w, e)
		var at := STYLE_AT + (STYLE_HYST if cur == "ground" else (-STYLE_HYST if cur == "air" else 0.0))
		want = "air" if sc > at else "ground"
		e["air_sc"] = sc
	if want != cur and (cur == "" or m.mission_t - float(e.get("style_at", -99.0)) >= STYLE_HOLD):
		_set_style(w, e, want)


func _air_score(w: Wingman, e: Dictionary) -> float:
	if not e.has("lean"):
		e["lean"] = randf_range(-0.3, 0.3)
	var sc: float = float(e["lean"]) + float(STYLE_CLS.get(String(e.get("cls", "VETERAN")), 0.0))
	var tgt = e.get("seen", null)
	var tp: Vector3 = tgt.pos if tgt != null and is_instance_valid(tgt) else _known(w, e)
	var to := Vector3(tp.x - w.pos.x, 0, tp.z - w.pos.z)
	var d := to.length()
	if tgt != null and is_instance_valid(tgt):
		var tv := Vector3(tgt.vel.x, 0, tgt.vel.z)
		if tv.length() > 60.0:
			sc += 1.0  # (it's flying: you can't hold a spot against that)
			if d > 1.0 and tv.normalized().dot(to / d) > 0.6:
				sc += 0.8  # (and running)
	if d > 700.0:
		sc += 0.6
	sc += (_openness(w.pos, tp) - 0.5) * 1.0  # (open ground: passes; broken ground: the cover fight)
	if w.propellant < 25.0:
		sc -= 1.0
	return sc


## How open the ground is between it and the target (0..1): of six spots round it 150 m out, how many see the target.
func _openness(at: Vector3, tp: Vector3) -> float:
	var n := 0
	for k in 6:
		var a := float(k) * TAU / 6.0
		var q := at + Vector3(sin(a), 0, cos(a)) * 150.0
		q.y = Terrain.height(q.x, q.z)
		if _sees(q, tp):
			n += 1
	return float(n) / 6.0


func _can_fly(w: Wingman) -> bool:
	return w.alive and w.phase == "mech" and not w.downed and not w.jump_lost and w.propellant > 12.0


func _set_style(w: Wingman, e: Dictionary, style: String) -> void:
	var was := String(e.get("style", ""))
	e["style"] = style
	e["style_at"] = m.mission_t
	if style == "air":
		if w.puppet == null or w.puppet == air:
			w.puppet = air
		w.story_post = Vector3.INF
		e.erase("air")
	else:
		if w.puppet == air:
			w.puppet = null
		e["spot_t"] = 0.0
		_set_mode(e, "hunt", 0.0)
	if was != "" and was != style:
		_tlog("TSFFIGHT %.1f %s %s -> %s (air score %.2f)" % [m.mission_t, w.callsign, was, style, float(e.get("air_sc", 0.0))])


## The machine it knows best of (the last word on it), for the air fight's lead when none's in sight.
func _known_foe(w: Wingman, e: Dictionary):
	var best = null
	var bt := -INF
	var i: Dictionary = e.get("intel", {})
	for k in i:
		var o = i[k][2]
		if is_instance_valid(o) and o.alive and float(i[k][1]) > bt:
			bt = float(i[k][1])
			best = o
	return best


## For TsfAir.
func flee_point(w) -> Vector3:
	var g: Grp = st[w.get_instance_id()]["g"] if st.has(w.get_instance_id()) and st[w.get_instance_id()].has("g") else gs[0]
	return g.flee if g.flee.is_finite() else w.pos + Vector3(0, 0, -4000)


func foes_of(side: String) -> Array:
	return _foes(side)


func mission_t() -> float:
	return m.mission_t


# --- locked on, why it held fire ---

## THE PRESS: may this one shoot at the player now?
func _press_ok(w: Wingman, e: Dictionary) -> bool:
	var now: float = m.mission_t
	var id := w.get_instance_id()
	var waiting := 0
	for h in hostiles:
		if not is_instance_valid(h) or not h.alive:
			_press.erase(h.get_instance_id() if is_instance_valid(h) else 0)
			continue
		var he: Dictionary = st.get(h.get_instance_id(), {})
		if he.get("seen", null) == m.player and not _press.has(h.get_instance_id()):
			waiting += 1
	if _press.has(id):
		if now < float(_press[id]) or waiting == 0:
			return true  # (its turn; or nobody's waiting for it)
		_press.erase(id)
		e["press_cd"] = now + randf_range(PRESS_REST.x, PRESS_REST.y)
		return false
	if now < float(e.get("press_cd", -99.0)) or _press.size() >= PRESS_MAX:
		return false
	_press[id] = now + randf_range(PRESS_S.x, PRESS_S.y)
	return true


## What's on the PLAYER (the HUD's warning, scripts/hud_tsf.gd): the nearest of them shooting at you ("fire": a round in
## the last FIRE_WARN s), else the nearest with you as its target, in sight, in reach and its guns able to bear ("lock":
## bringing them on, or between bursts). {} none (and on a guest: the host flies them).
const FIRE_WARN := 0.7


func player_threat() -> Dictionary:
	if not _host or not engaged or m.player == null or not m.player.alive:
		return {}
	var now: float = m.mission_t
	var best := {}
	var n := 0
	for h in hostiles:
		if not is_instance_valid(h) or not h.alive or h.downed:
			continue
		var e: Dictionary = st.get(h.get_instance_id(), {})
		if e.is_empty() or bool(e.get("gone", false)) or e.get("seen", null) != m.player:
			continue
		var d: float = h.pos.distance_to(m.player.pos)
		var fire := now - float(e.get("fire_me", -99.0)) < FIRE_WARN
		if not fire:
			if d >= FIRE_R or (String(e.get("style", "")) == "air" and not air.bears(h, m.player.pos)):
				continue
		n += 1
		var rank := (0.0 if fire else 10000.0) + d
		if best.is_empty() or rank < float(best["rank"]):
			best = {"state": "fire" if fire else "lock", "pos": h.pos, "dist": d, "rank": rank}
	if not best.is_empty():
		best["n"] = n
	return best


## LOCKED ON: being shot at, and hit (TsfAir's dash chains).
func locked(e: Dictionary) -> bool:
	var now: float = m.mission_t
	return now - float(e.get("shot_at", -99.0)) < LOCK_SHOT and (now - float(e.get("hit_t", -99.0)) < LOCK_HIT
		or (now - float(e.get("hitw", -99.0)) < LOCK_WIN and int(e.get("hitc", 0)) >= LOCK_HITS))


## TsfAir's CHASED move (--tsf-log: the first few each side).
func evaded(w, what: String) -> void:
	var e: Dictionary = st.get(w.get_instance_id(), {})
	var side := String(e.get("side", "B"))
	_evades[side] = int(_evades.get(side, 0)) + 1
	if _log and int(_evades[side]) <= 12:
		_tlog("TSFFIGHT %.1f %s EVADE: %s" % [m.mission_t, w.callsign, what])


func dashed(w, n: int) -> void:
	var e: Dictionary = st.get(w.get_instance_id(), {})
	var side := String(e.get("side", "B"))
	_dashes[side] = int(_dashes[side]) + 1
	if _log and int(_dashes[side]) <= 6:
		_tlog("TSFFIGHT %.1f %s LOCKED ON: a chain of %d dashes" % [m.mission_t, w.callsign, n])


func _held(e: Dictionary, why: String, dt: float) -> void:
	if not _log:
		return
	var b: Dictionary = _blk[String(e["side"])]
	b[why] = float(b.get(why, 0.0)) + dt


func _blk_text(side: String) -> String:
	var b: Dictionary = _blk[side]
	var out: Array = []
	for k in b:
		out.append("%s %.0f" % [k, float(b[k])])
	return "{" + " ".join(out) + "}"
