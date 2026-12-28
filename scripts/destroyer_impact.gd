class_name DestroyerImpact
extends RefCounted
## The Destroyer-class collision damage model (the Developer, 2026-10-11): a hit from one is
## brutal but readable, and not an instant kill on its own.
##
## RAM (it runs into a TSF, or a TSF runs into its crest): f = the closing speed along its heading
## (its speed less the TSF's own along that line; a TSF charging into it adds) as a share of
## its own top speed (Swarm._d_top). A glancing contact (off the rim of the frill, wide of its
## middle) counts GLANCE_MIN..1 of that. The severity e then falls in a band:
##   e < SHOVE_E   a shove: light leg damage, thrown aside, stays on its feet
##   e < CATA_E    heavy: damage over every part (HEAVY_*), shoved aside and knocked flat
##                 (PilotMech / Wingman stun): back up in STUN_T s if nothing else is at it
##                 (a hit while it lies there keeps it down: STUN_HELD); repeated hits stack
##   e >= CATA_E   catastrophic (square on at or near its top speed only): every part wrecked
##                 (CATA_*), knocked down for good (the lethal downed: crippled, the breach timer
##                 runs): eject or self-destruct. Not a kill unless the torso actually goes
##                 (it takes CATA_TORSO: a sound hull survives it).
## TOP (a TSF coming onto its back: its feet TOP_Y m or more over the Destroyer's at contact):
##   k from the sink rate plus TOP_SLIDE x the speed across its back: the legs take it (the near
##   one TOP_NEAR x k, the other TOP_FAR x k: torn off from k ~0.9 / ~1.4), the torso a token
##   share, never past 1 hp: never a kill on its own. Thrown up and off; on its legs (not on its
##   jets) k >= TOP_TRIP trips it flat (the stun).
## Encoded for the wire (Swarm.player_hit -> Net hits): kind "destroyer_ram" / "destroyer_top",
## amount the severity (e / k), part "x,y,z,leg": the shove (world m/s) and, for TOP, the near
## leg ("l" / "r"). Old kinds stay for allied units and for crushing ("destroyer": downed, a pod).

const TOP_Y := 8.0  # m: feet this far over its feet at contact: onto its back, not into its path
const SHOVE_E := 0.2
## (the Developer 2026-12-09: "literally touching a stationary destroyer also knocks you down": the TSF's own speed into a
## parked one counted as its charge, ~40 km/h past SHOVE_E. Under STILL_V m/s of its own it only ever shoves.)
const STILL_V := 4.0
const CATA_E := 0.85
const GLANCE_MIN := 0.45  # a contact at the rim of its frill counts this share of the closing speed
const SQUARE_X := 6.5  # m off its centre line: square on (Swarm KINDS w x 0.36)
const RIM_X := 13.5  # ...out to its rim (KINDS r + 1.5)
## Heavy band, by s = (e - SHOVE_E) / (CATA_E - SHOVE_E): [at s 0, at s 1] per part.
const HEAVY := {"torso": [20.0, 50.0], "l_leg": [22.0, 60.0], "r_leg": [22.0, 60.0], "l_arm": [15.0, 40.0], "r_arm": [15.0, 40.0],
	"head": [10.0, 30.0], "l_jump": [10.0, 30.0], "r_jump": [10.0, 30.0], "l_pintle": [10.0, 30.0], "r_pintle": [10.0, 30.0]}
## Catastrophic, by s = (e - CATA_E) / 0.5 (to 1): [at s 0, at s 1].
const CATA := {"torso": [70.0, 95.0], "l_leg": [70.0, 95.0], "r_leg": [70.0, 95.0], "l_arm": [55.0, 80.0], "r_arm": [55.0, 80.0],
	"head": [50.0, 75.0], "l_jump": [40.0, 50.0], "r_jump": [40.0, 50.0], "l_pintle": [35.0, 50.0], "r_pintle": [35.0, 50.0]}
const SHOVE_LEG := [6.0, 18.0]  # the shove band: each leg, e 0 .. SHOVE_E
const STUN_T := [3.0, 5.5]  # s flat after a heavy hit (s 0 .. 1), then the get-up (PilotMech.PIN_RISE)
const STUN_HELD := 2.0  # s more flat for every blow that lands while it's down
const SIDE_V := [8.0, 14.0, 30.0]  # m/s thrown aside: the shove band, heavy at s 0, heavy at s 1
const CARRY := 0.35  # of its own speed the TSF is carried along its heading
const UP_V := [3.0, 8.0]  # m/s thrown up (shove .. catastrophic)
const TOP_SAFE := 5.0  # m/s (sink + TOP_SLIDE x the speed across its back): a touch
const TOP_RANGE := 30.0  # ...k = 1 at TOP_SAFE + this
const TOP_SLIDE := 0.3
const TOP_NEAR := 55.0  # (was 110 / 70: legs torn off from k ~0.9 / ~1.4, nearly every NOE pass over one. The Developer
const TOP_FAR := 30.0  # 2026-11-17: "tune the ram so it doesnt just rip legs off every time, it should throw the TSF")
## THE THROW (the Developer 2026-11-17: "it should throw the TSF and possibly ground it depending on speed and angle so its
## more serious than just losing legs and flying home"; "thrown suddenly at an angle, the jump units are gonna be positioned
## wrong anyway so the whole thing will probably crash into the ground, unless it was a glancing hit"). A TSF on its jets
## coming across a Destroyer-class's back: the blow's severity k (its speed across the back and its sink), weighed by how
## square it came down (steep: its sink against its slide; a skim off the frill counts less) - top_fate():
##   under TOP_GLANCE   a glancing hit: thrown aside and up, it catches itself (still flying)
##   under TOP_CRASH    slammed into the ground: knocked flat (the stun, longer the harder) among them, can get up
##   from TOP_CRASH     a crash: down for good (crippled: eject or self-destruct)
const TOP_GLANCE := 0.45
const TOP_CRASH := 1.2
const TOP_TORSO := 8.0
const TOP_TRIP := 0.5
const DEDUPE_MS := 600  # one collision is one blow (the charge contact and the body contact both see it)


## The blow a Destroyer (at cpos, heading yaw, v m/s, its own top speed) deals a TSF at ppos
## (feet) moving at pvel: [kind, part, amount] for Swarm.player_hit / main.gd's hits.
static func describe(cpos: Vector3, yaw: float, v: float, top: float, ppos: Vector3, pvel: Vector3) -> Array:
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(-fwd.z, 0.0, fwd.x)
	var rel := Vector3(ppos.x - cpos.x, 0.0, ppos.z - cpos.z)
	var across := rel.dot(right)
	var dvel := fwd * v
	if ppos.y - cpos.y >= TOP_Y:
		var flat := Vector3(pvel.x - dvel.x, 0.0, pvel.z - dvel.z)
		var sink := maxf(-pvel.y, 0.0)
		var k := (sink + TOP_SLIDE * flat.length() - TOP_SAFE) / TOP_RANGE
		var side := right * (1.0 if across >= 0.0 else -1.0)
		var kk := clampf(k, 0.0, 1.5)
		var throw := dvel * 0.5 + side * (4.0 + 6.0 * kk) + Vector3(0.0, 4.0 + 6.0 * kk, 0.0)
		# The near leg: the one on the side of its back it came down on (a TSF facing anywhere: by its
		# own right, worked out by the receiver from "l" / "r" of the Destroyer's frame).
		var steep := clampf(sink / maxf(sink + TOP_SLIDE * flat.length(), 0.1), 0.0, 1.0)
		return ["destroyer_top", _enc(throw, "r" if across >= 0.0 else "l") + ",%.2f" % steep, snappedf(k, 0.001)]
	var vc := maxf(v - pvel.dot(fwd), 0.0)
	var f := vc / maxf(top, 1.0)
	var g := clampf((absf(across) - SQUARE_X) / (RIM_X - SQUARE_X), 0.0, 1.0)
	var e := f * lerpf(1.0, GLANCE_MIN, g)
	if g > 0.0:
		e = minf(e, CATA_E - 0.01)  # (a glancing blow is never the catastrophic one)
	if v < STILL_V:
		e = minf(e, SHOVE_E - 0.01)  # (standing still, it isn't ramming anything: run into it and you're shoved off, never knocked flat)
	var shove := ram_shove(e, fwd, right * (1.0 if across >= 0.0 else -1.0), v)
	return ["destroyer_ram", _enc(shove, "-"), snappedf(e, 0.001)]


## The world velocity a ram of severity e throws the TSF at (side: the way it's thrown, flat unit).
static func ram_shove(e: float, fwd: Vector3, side: Vector3, v: float) -> Vector3:
	if e >= CATA_E:
		return fwd * v * 0.4 + side * SIDE_V[1] + Vector3(0.0, UP_V[1], 0.0)  # (flung off its prow: clear of its feet)
	if e < SHOVE_E:
		return fwd * v * CARRY * 0.5 + side * SIDE_V[0] + Vector3(0.0, UP_V[0] * 0.5, 0.0)
	var s := (e - SHOVE_E) / (CATA_E - SHOVE_E)
	return fwd * v * CARRY + side * lerpf(SIDE_V[1], SIDE_V[2], s) + Vector3(0.0, lerpf(UP_V[0], UP_V[1], s), 0.0)


static func _enc(vel: Vector3, leg: String) -> String:
	return "%.1f,%.1f,%.1f,%s" % [vel.x, vel.y, vel.z, leg]


## The shove a hit carries (world m/s).
static func shove_of(part: String) -> Vector3:
	var a := part.split(",")
	if a.size() < 3:
		return Vector3.ZERO
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


## TOP: how square it came down (0 a skim across its back .. 1 straight down onto it); 0.5 if not sent.
static func steep_of(part: String) -> float:
	var a := part.split(",")
	return clampf(float(a[4]), 0.0, 1.0) if a.size() > 4 else 0.5


## THE LEG RIP (the Developer 2026-11-17: "still allow a leg rip off with a destroyer hit just not every single time ...
## if its a high speed, more likely to lose leg"): the chance a TOP blow of severity k tears the near leg clean off
## (whole, past any floor): RIP_K0 nothing, rising to RIP_MAX; the far leg at RIP_FAR of that. ~15 % at k 0.75
## (a flat pass at ~320 km/h), ~40 % at k 1.1 (~470 km/h), ~80 % at k 1.7 (~680 km/h).
const RIP_K0 := 0.5
const RIP_SPAN := 1.5
const RIP_MAX := 0.85
const RIP_FAR := 0.4


static func rip_chance(k: float) -> float:
	return clampf((k - RIP_K0) / RIP_SPAN, 0.0, RIP_MAX)


## THE THROW's outcome for a TSF on its jets (see TOP_GLANCE): 0 thrown and caught, 1 slammed down (flat), 2 a crash.
static func top_fate(k: float, steep: float) -> int:
	var e := k * lerpf(0.6, 1.0, steep)  # (a shallow skim off its back is the glancing one; a square one isn't)
	if e < TOP_GLANCE:
		return 0
	return 2 if e >= TOP_CRASH else 1


## TOP: the near leg's side in the Destroyer's frame ("l" / "r"), "" for a ram.
static func leg_of(part: String) -> String:
	var a := part.split(",")
	return a[3] if a.size() > 3 and a[3] != "-" else ""


## 0 a shove, 1 heavy (knocked flat, can get up), 2 catastrophic (down for good).
static func band(kind: String, amount: float) -> int:
	if kind == "destroyer_top":
		return 1 if amount >= TOP_TRIP else 0
	if amount >= CATA_E:
		return 2
	return 1 if amount >= SHOVE_E else 0


## What the blow does to each part ({part: damage}). near_leg: TOP's near leg in the TSF's own
## frame ("l_leg" / "r_leg"). Leg / limb damage is capped at what's left by the receiver
## (cap_parts): nothing spills over into the hull.
static func plan(kind: String, amount: float, near_leg := "l_leg") -> Dictionary:
	var out := {}
	if kind == "destroyer_top":
		var k := maxf(amount, 0.0)
		if amount <= 0.0:
			out["l_leg"] = 5.0
			out["r_leg"] = 5.0
			return out
		out[near_leg] = TOP_NEAR * k
		out["r_leg" if near_leg == "l_leg" else "l_leg"] = TOP_FAR * k
		out["torso"] = TOP_TORSO * k
		return out
	var e := maxf(amount, 0.0)
	if e < SHOVE_E:
		var ls := lerpf(SHOVE_LEG[0], SHOVE_LEG[1], e / SHOVE_E)
		out["l_leg"] = ls
		out["r_leg"] = ls
		return out
	var tbl: Dictionary = CATA if e >= CATA_E else HEAVY
	var s := clampf((e - CATA_E) / 0.5, 0.0, 1.0) if e >= CATA_E else (e - SHOVE_E) / (CATA_E - SHOVE_E)
	for pn in tbl:
		out[pn] = lerpf(float(tbl[pn][0]), float(tbl[pn][1]), s)
	return out


## Seconds flat after a heavy blow (amount: its severity).
static func stun_time(kind: String, amount: float) -> float:
	if kind == "destroyer_top":
		return lerpf(STUN_T[0] * 0.8, STUN_T[1] * 0.8, clampf((amount - TOP_TRIP) / 1.0, 0.0, 1.0))
	return lerpf(STUN_T[0], STUN_T[1], clampf((amount - SHOVE_E) / (CATA_E - SHOVE_E), 0.0, 1.0))


## A TOP blow's near leg in the TSF's own frame: the Destroyer-frame side ("l" / "r") turned into
## the TSF's (the hit came from that side of its back: from the TSF's facing, the leg nearer it).
static func near_leg(part: String, shove: Vector3, tsf_yaw: float) -> String:
	var side := Vector3(shove.x, 0.0, shove.z)
	if side.length() < 0.1:
		return "l_leg" if leg_of(part) == "l" else "r_leg"
	# Thrown out to one side: the Destroyer's back was on the other; the leg on that side touched first.
	var tsf_right := Vector3(cos(tsf_yaw), 0.0, -sin(tsf_yaw))
	return "l_leg" if side.dot(tsf_right) > 0.0 else "r_leg"


## Human-readable for logs.
static func band_name(kind: String, amount: float) -> String:
	if kind == "destroyer_top":
		return "TOP k %.2f%s" % [amount, " (trip)" if amount >= TOP_TRIP else ""]
	return ["SHOVE", "HEAVY", "CATASTROPHIC"][band(kind, amount)] + " e %.2f" % amount
