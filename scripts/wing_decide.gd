class_name WingDecide
extends RefCounted
## THE DECISION STEP (docs/wing_ai.md, the Developer 2026-11-07). One place where a wingman chooses what it is doing,
## each option scored from its WingPicture, the highest taken. Behaviours move in here one at a time, worst first (by
## the watchdog's counts on the Developer's seeds); what hasn't moved yet still lives in Wingman's own rules.
## Options: fight, evade, avoid, cover, rearm, order, home. So far the choices made here are:
##   SUPPLY (once a think): what a pilot does about its own state (Wingman._supply_think):
##     home      legless with lift left: pull out for home (the 2026-11-03 rule, unchanged: it always wins)
##     withdraw  nothing it can fire, or dry under a low ceiling / short of propellant: out on the deck (the retreat)
##     hold      dry under an open sky with the tank to pay: up over every BETA's reach (THE DRY RULE's hold)
##     rearm     already sent to a supply (FlightNav.Rearm): carry on
##     fight     anything else: rounds left (hands, pylons or the 120 mm), or a blade in a free hand
##   ENGAGE (the IDLE fix, see engage_score): an armed pilot with BETA in its guns' reach that hasn't fired: what its
##     guns are short of, and the move that fixes it.
## Skill shapes the choice through the PILOT CLASS skill values (as HardDash.ai_chance / ai_blunder and THE TALL BODY's
## DZA_* do): an ACE reads it sooner and picks well; a ROOKIE reacts late, misjudges, and now and then freezes.
## Every choice that changes is logged (WINGDECIDE lines, --wingdecide-log for every think's scores).

const DRY_ROOM := 56.0  # m of open sky over the ground a dry hold needs (Wingman.DRY_ROOM)
const DRY_FUEL := 20.0  # % propellant under which there's no hovering dry (Wingman.DRY_FUEL)
const DRY_THRUST := 0.6
static var _log := "--wingdecide-log" in OS.get_cmdline_user_args()


## THE TARGET (Wingman._pick_target, each re-pick): keep shooting the one it's on (index `ci` of the scored candidates,
## its score already carrying Wingman.TARGET_STICK), unless the best other is worth more by KEEP_MARGIN x its skill
## `hd` (PILOT CLASS "hd", 0 green .. 1 the best). A green pilot's eye wanders to whatever's a little better; a good one
## finishes what it's on and turns only for what matters (a Laser-class +400, a mate's attackers +140, a Grappler-class
## close +70 all clear it).
const KEEP_MARGIN := 40.0


static func keep_target(scores: PackedFloat32Array, ci: int, hd: float) -> bool:
	var best := -INF
	for i in scores.size():
		if i != ci and scores[i] > best:
			best = scores[i]
	return best - scores[ci] < KEEP_MARGIN * clampf(hd, 0.0, 1.0)


## keep_target with the best of the others and its own score already found (WINGPICK: WingGrid.pick_top).
static func keep_vs(best: float, own: float, hd: float) -> bool:
	return best - own < KEEP_MARGIN * clampf(hd, 0.0, 1.0)


## WALKING THE FIRE (Wingman._shoot, a new target picked while it was firing on the last): the next one within WALK_ANG
## of where its guns already point is a follow-up, not a new sighting: its reaction time x WALK_REACT (lerped green ..
## the best on hd). Without it a flight passing a herd at NOE speed swung to the next Tank-class every 0.4 s as the
## last left its arc, restarted the whole reaction each time, and never fired (the watchdog's IDLE, "switch 11, react
## 11"). A target off to the side is a fresh sighting, as before.
const WALK_ANG := deg_to_rad(35.0)
const WALK_REACT := Vector2(0.6, 0.25)


static func react_k(ang: float, hd: float) -> float:
	return lerpf(WALK_REACT.x, WALK_REACT.y, clampf(hd, 0.0, 1.0)) if ang < WALK_ANG else 1.0


## AHEAD AT NOE SPEED (Wingman._pick_target, in NOE): a target `along` m ahead along its hull stays in the guns' arc for
## seconds; one beside it is gone before the reaction's over. NOE_AHEAD a metre ahead, up to NOE_AHEAD_MAX m.
const NOE_AHEAD := 2.2
const NOE_AHEAD_MAX := 400.0


static func noe_ahead(along: float) -> float:
	return clampf(along, 0.0, NOE_AHEAD_MAX) * NOE_AHEAD


## The supply choice: one of "home", "withdraw", "hold", "rearm", "fight", with the reason. `blade`: a sword it can
## take up in a free hand (MeleeAI's own out-of-rounds fight); `able`: not scripted / tough / hostile, up, not pinned.
static func supply(p: WingPicture, legless_lift: bool, unarmed: bool, blade: bool, able: bool) -> Array:
	var sc := {"fight": 10.0}
	var why := {"fight": "rounds left"}
	if legless_lift:
		sc["home"] = 1000.0  # (the legless rule: always)
		why["home"] = "both legs gone, lift left"
	if unarmed:
		sc["withdraw"] = 500.0
		why["withdraw"] = "nothing left to fight with"
	if p.dry and able and not p.rearming and not blade and p.panic == "":
		if p.room >= DRY_ROOM and p.fuel > DRY_FUEL and p.thrust > DRY_THRUST:
			sc["hold"] = 80.0
			why["hold"] = "dry, the sky open (%s) and the tank at %.0f%%" % ["no ceiling" if p.room == INF else "%.0f m" % p.room, p.fuel]
		elif p.thrust > 0.0:
			sc["withdraw"] = maxf(float(sc.get("withdraw", 0.0)), 70.0)
			why["withdraw"] = "dry, no sky to hold in (ceiling %s over the ground, tank %.0f%%)" % ["none" if p.room == INF else "%.0f m" % p.room, p.fuel]
	if p.rearming:
		sc["rearm"] = 90.0
		why["rearm"] = "off to a supply"
	var best := "fight"
	for k in sc:
		if float(sc[k]) > float(sc[best]):
			best = k
	return [best, String(why[best])]


## RESCUE (the Developer 2026-11-08: "AI also needs rules for trying to rescue downed team mates as a priority, covering
## fire, maybe grabbing an ejected pod by freeing a hand up etc"). A mate in trouble (knocked down, pinned, legless on
## the ground, swamped with clingers, or sat in a landed pod) is high on every pilot's list: an AI wingmate, the player,
## a human in co-op. Each think a pilot that sees one scores going in, against its own state and how hopeless it is:
##   + RESCUE_BASE, + the partner's bonus (the romance: a partner fights fiercer for you, PARTNER_K + PARTNER_LVL x level)
##   - the threat round the mate as this pilot reads it (a Tank- or Soldier-class 1, a Grappler-class 4, a Destroyer-
##     class 8: RISK_K each), misread by a green pilot (its reading is off by up to MISREAD x (1 - hd), one way or the
##     other, rolled once a downing: rash or timid, consistently)
##   - the way there (DIST_K a metre), its own state (a dry machine can't clear them, but it can still grab a pod; short
##     of propellant, badly hurt, crippled), a pod under a low laser ceiling a little more (the swoop in)
## Over COMMIT it goes in, after its HESITATE (a green pilot a few seconds, the best none); under ABORT it calls it off.
## Only one pilot goes in for each mate (the best score claims it: claim()), the rest cover: their guns on what's at the
## mate (Wingman._pick_target), from where they are. Never the whole flight into certain death.
const RESCUE_BASE := 110.0
const PARTNER_K := 30.0
const PARTNER_LVL := 15.0
const RISK_K := 2.4
const DIST_K := 1.0 / 25.0
const COMMIT := 45.0
const ABORT := 15.0
const MISREAD := 0.7
const HESITATE := Vector2(3.0, 0.2)  # s, green .. the best
const KIND_RISK := {"tank": 1.0, "warrior": 1.0, "grappler": 4.0, "destroyer": 8.0, "laser": 0.5}
static var claims := {}  # mate instance id -> [rescuer, score, Time.get_ticks_msec()]
static var stats := {}  # PILOT CLASS -> {commit, abort, hesitate, saved_pod, cleared, lost}
static var _rescue_off := "--wing-rescue=off" in OS.get_cmdline_user_args()  # (tests: the old wing: no rescue, no cover)


static func rescue_on() -> bool:
	return not _rescue_off


static func stat(cls: String, what: String) -> void:
	var c := cls if cls != "" else "VETERAN"
	if not stats.has(c):
		stats[c] = {"commit": 0, "abort": 0, "hesitate": 0, "saved_pod": 0, "cleared": 0, "lost": 0}
	stats[c][what] = int(stats[c].get(what, 0)) + 1


## The threat round a mate in trouble (risk units: KIND_RISK each, within r m): the awake BETA there and those still in
## a formation's mass on top of it (Swarm.near_all's walk, by kind). Only while a mate's in trouble.
static func risk_at(at: Vector3, r: float) -> float:
	var sw = Game.swarm
	if sw == null:
		return 0.0
	var k := 0.0
	var r2 := r * r
	for c in sw._active:
		var p: Vector3 = Swarm.bpos(c)
		if Swarm.balive(c) and (p.x - at.x) * (p.x - at.x) + (p.z - at.z) * (p.z - at.z) < r2:
			k += float(KIND_RISK.get(String(Swarm.bkind(c)), 1.0))
	for b in sw.blobs:
		if b.get("asleep", false):
			continue
		var bp: Vector3 = b["pos"]
		if absf(bp.x - at.x) > r + float(b["rx"]) + 200.0 or absf(bp.z - at.z) > r + float(b["rz"]) + 200.0:
			continue
		for c in b["creatures"]:
			if Swarm.bdet(c) or not Swarm.balive(c):
				continue
			var off: Vector3 = Swarm.boff(c)
			var x := bp.x + off.x - at.x
			var z := bp.z + off.z - at.z
			if x * x + z * z < r2:
				k += float(KIND_RISK.get(String(Swarm.bkind(c)), 1.0))
	return k


## The score for going in: [score, why]. misread: this pilot's reading error (WingDecide.misread, rolled once a
## downing); partner: the romance level with the mate (0 none); pod: the mate is in a landed pod.
static func rescue_score(p: WingPicture, risk: float, dist: float, misread_k: float, partner: int, pod: bool) -> Array:
	var seen := risk * misread_k
	var s := RESCUE_BASE - seen * RISK_K - dist * DIST_K
	var why := "risk %.0f (read as %.0f), %.0f m" % [risk, seen, dist]
	if partner > 0:
		s += PARTNER_K + PARTNER_LVL * partner
		why += ", her partner"
	if p.dry and not pod:
		s -= 60.0
		why += ", dry"
	if p.fuel < 20.0:
		s -= 40.0
		why += ", low tank"
	if p.hull < 0.35:
		s -= 30.0
		why += ", badly hurt"
	if p.legless or p.thrust <= 0.3:
		s -= 200.0
		why += ", can't fly"
	if pod and p.room < 40.0:
		s -= 10.0
		why += ", a low ceiling"
	return [s, why]


## A green pilot reads the danger wrong, rashly or timidly, one way for the whole downing.
static func misread(hd: float) -> float:
	return 1.0 + (1.0 - clampf(hd, 0.0, 1.0)) * randf_range(-MISREAD, MISREAD)


static func hesitate(hd: float) -> float:
	return lerpf(HESITATE.x, HESITATE.y, clampf(hd, 0.0, 1.0)) * randf_range(0.6, 1.4)


## Claim the rescue of mate `m` for `w` with score `s`: true while it's w's (the best score in the last second, or the
## holder's own). The rest cover.
static func claim(m: Object, w: Object, s: float) -> bool:
	var id := m.get_instance_id()
	var now := Time.get_ticks_msec()
	var c = claims.get(id)
	if c == null or not is_instance_valid(c[0]) or c[0] == w or now - int(c[2]) > 1200 or s > float(c[1]) + 15.0:
		claims[id] = [w, s, now]
		return true
	return false


static func release(m: Object, w: Object) -> void:
	if m == null or not is_instance_valid(m):
		return
	var c = claims.get(m.get_instance_id())
	if c != null and c[0] == w:
		claims.erase(m.get_instance_id())


static func rescuer_of(m: Object):
	var c = claims.get(m.get_instance_id()) if m != null and is_instance_valid(m) else null
	return c[0] if c != null and is_instance_valid(c[0]) and Time.get_ticks_msec() - int(c[2]) < 1500 else null


## FIGHT OR FORMATION (Wingman's think): jump mode and the fight, or the NOE slot. The rules as they were, in the order
## they were (the later one wins), in one place:
##   the lead in jump mode, or dead with BETA within 250 m: fight;
##   the slot stopped dead with a herd round her (HERD_FIGHT_N, the Developer 2026-10-23 #2: "pilots should never stop
##   and just do nothing above a herd"): fight;
##   THE KILL DOCTRINE's strike (not dry): the NOE slot over them, never down among them;
##   an awake Fort-class near: fight;
##   THE RESCUE: going in, fight; a pod in its hand, the slot's NOE flight home;
##   off to rearm: jump mode, to the supply;
##   the Hive's tunnels with BETA close in a bore: fight.
static func fight_or_formation(lead_jump: bool, lead_dead_beta: bool, herd_stopped: bool, strike: bool, fort: bool, rescue: String,
		rearm: bool, tunnel: bool) -> bool:
	var f := lead_jump or lead_dead_beta
	if not f and herd_stopped:
		f = true
	if strike:
		f = false
	if fort:
		f = true
	if rescue == "rescue":
		f = true
	elif rescue == "carry":
		f = false
	if rearm or tunnel:
		f = true
	return f
