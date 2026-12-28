class_name HardDash
extends RefCounted
## THE HARD DASH (the Developer 2026-10-25: "ALT + movement key give a large / HARD / high G dash that covers
## significant ground (anime / VN style), that pilots can use (the more skilled the pilot, the more appropriate the
## use)"). LEFT ALT + W / A / S / D on the legs, in jump mode (hovering, on the units) and in NOE (NOE_*: the same
## slam on top of the flight; the brief widened the same day: "ground mode and jump mode comparable"); never HAF.
## One routine, tuned per mode, for every machine: the player's (PilotMech._hd_*), the AI wing's (Wingman._hd_*: the same
## profile, the same costs, chosen by PILOT CLASS skill "hd"), and what other machines draw (the state's
## PilotMech.HD_BIT: NET_PROTOCOL 77). docs/hard_dash.md has the numbers, the reasons and the open questions.
##
## The move, phase by phase (PHASE_*):
##   WIND     the legs crouch (on the ground: WIND_LEGS s) or the hull leans into it (in the air: WIND_AIR s);
##            the tell, and the moment it can't be taken back
##   BURN     the jump units slammed to full: RAMP s from where it was going to V[k] (the high-G kick:
##            G_KICK[k] on the pilot), held BURN[k] s, the machine skimming SKIM m off the ground; steering
##            dead, Space / C dead, it goes where it was pointed
##   BRAKE    the units swing round and retro-fire (BRAKE m/s^2): from the legs it plants and skids on its
##            feet (the dirt ploughed up), from the units it brakes in the air; down to END_V
##   RECOVER  RECOVER s braced (RECOVER_AIR in the air): no moving, jumping or dashing. Then the next can go at
##            once (no cooldown: the Developer 2026-10-25, "I don't want to punish players for high-skill play").
## Distances (THE ALT SET REWORK, the Developer 2026-11-11: "Alt + directionkey dashes like now, but increase the range to
## 150m"): about 150 m every way, on the legs, on the units and NOE's A / D (distance()). It was ~100 m from 2026-11-06 (git tag
## dash-before-100m is the tuning before that: forward ~239 m, left / right ~191 m, back ~157 m). Vertical: Alt + Space /
## Alt + C 100 m in jump mode (VERT_DIST), 50 m in NOE (VERT_DIST_NOE); on the legs Alt + Space is THE BIG JUMP (K_JUMP).
## CHAINING (the Developer 2026-11-11: "Allow rapid chaining of these moves, its only heat that should stop them"): a fresh
## press may cut short the last one's BRAKE and RECOVER (never its burn or the wind-up tell; not the big jump's landing
## brace nor NOE's hard burn: PilotMech._hd_chainable). The units don't cool from the wind to the end of the brake, so
## heat (HEAT a dash) is the limit: four chained back to back overheat them.
## Costs (retuned 2026-10-25, the Developer: no guzzling fuel for skilled play): PROP % of a tank (the old dash's), HEAT
## a dash (no cooling while it burns), the committed, braced, vulnerable dash itself, and the G (g_event: the passenger's
## strain hook). The big jump JUMP_PROP; NOE's hard burn HB_PROP and HB_HEAT.
## Clingers: SHED_1 for the first thrown off at the kick, SHED_2 for a second, SHED_PLANT at the plant.

## Ways, in SwordCqb.LUNGE_KEYS order (the sword's directional attacks take the dash's way as their double tap).
const K_FWD := 0
const K_BACK := 1
const K_LEFT := 2
const K_RIGHT := 3
## THE VERTICAL HARD DASH (the Developer 2026-11-05: "an Alt+Space and Alt+C move, to quickly adjust vertical height,
## by say 20 m or 25 m - for emergency jumping over Destroyer-class and getting under sudden laser ceilings while
## targeted"): Alt + Space UP, Alt + C DOWN, the same move (the same phases, costs, signals and HD_BIT) on the
## vertical: VERT_DIST m in well under a second, a retro-brake at the new height, the braced moment, then held there.
## Not one of the sword's lunge ways (SwordCqb takes K_FWD..K_RIGHT only).
const K_UP := 4
const K_DOWN := 5
## THE LATCH (the Developer 2026-11-09: "if you alt dash into something like a building, you enter a brief latch mode where if
## you tap a direction key you shoot off in another dash at that angle"; "S would just be back the way you came, yes build it
## and allow for fort class"; "the legs brace against the thing latched to"): a level hard dash that meets a building, a
## cliff or a Fort-class roughly square on stops dead, feet on it (PilotMech._wl_*, MechModel._brace_pose). LATCH_T s
## to kick off with a fresh key, which is a real hard dash; else the legs come off and it hovers or drops.
const LATCH_T := 0.6  # s braced on the surface
const LATCH_OFF := 4.4  # m from the machine's feet point to the surface along its normal (every kind of surface: the model plants the soles from this)
const LATCH_SQUARE := 0.6  # cos of the most off square a dash still latches (~53 deg); a scrape past that has today's consequences
const LATCH_MIN_V := 18.0  # m/s: slower than this (the brake's tail) it's a bump
const LATCH_SLOPE_NY := 0.77  # terrain's normal.y under this (steeper than ~40 deg) is a face; gentler the skim's own business
const LATCH_MASS := 0.5  # Props.prop_mass of the least building that holds a TSF (huts up); a shed or a greenhouse still bursts
const LATCH_COOL := 0.25  # s after leaving before it can latch again (never back onto what it just left)
const LATCH_SWING_T := 0.35  # s the view swings round to the way it's leaving, faced with the wall (A / D)
const LATCH_SWING_BACK_T := 0.5  # s for the full half turn (S): a shade quicker than the rotation burn's 0.6, so it's round before the brake
const LATCH_CLEAR := 14.0  # m over the top a kick-off up (W / Space) ends at
const LATCH_OVER_V := 30.0  # m/s over the top once clear of it, inward (the rise itself is straight up the face)
## THE BIG JUMP (the Developer 2026-11-11: "Whilst on the ground: Alt + Space = a big powered jump, the mech crouches/braces like
## its jumping then launches off in a large quite vertical jump that covers a lot of distance"): on the legs Alt + Space. A deep
## crouch (JUMP_WIND s: the tell), the launch (JUMP_LAUNCH s, legs and units together), then powered both ways (the units drive it up
## and drive it down again, no floating: JUMP_V_UP, JUMP_A_TOP, JUMP_HANG, JUMP_A_DOWN) to about JUMP_APEX m up and JUMP_RANGE m along, the
## way the WASD held at the press leans it (none: the hull's heading). The units fire a last-moment retro so it lands on its
## legs at about JUMP_LAND_V (under LAND_SAFE: no damage), a hard plant and JUMP_BRACE s braced (not cut short by a chained
## press: the jump's price). Committed, no steering; it puts you in laser reach on purpose. The latch works if it meets a wall.
## Player only for now (the AI wing doesn't jump).
const K_JUMP := 6
const NAMES := ["FORWARD", "BACK", "LEFT", "RIGHT", "UP", "DOWN", "JUMP"]

const PHASE_NONE := 0
const PHASE_WIND := 1
const PHASE_BURN := 2
const PHASE_BRAKE := 3
const PHASE_RECOVER := 4

const V := [120.0, 120.0, 120.0, 120.0]  # m/s at full (~430 km/h; it was 140, 100, 120, 120)
const BURN := [0.71, 0.71, 0.71, 0.71]  # s held at V after the ramp (~150 m, 2026-11-11; it was 0.28 for ~100 m, before that 1.1, 1.1, 1.05, 1.05)
const RAMP := 0.3  # s from the start speed to V
const AT_SPEED_K := 0.85  # (of V) from this fast that way, a dash is one "at speed": kicked over it, its speed handed back
const AT_SPEED_TOP := 166.7  # m/s (600 km/h, the NOE cruise's): chained dashes stop adding here
const AT_SPEED_KICK := 28.0  # m/s (100 km/h) over the speed it had, for a dash started faster than V's ramp would help (speed_at)
const BRAKE := 150.0  # m/s^2: the retro and the feet biting (~14 g into the straps)
const END_V := 20.0  # m/s handed back to the legs / the units
const WIND_LEGS := 0.14  # s crouched before it goes (the tell)
const WIND_AIR := 0.08
const RECOVER := 0.45  # s braced after the plant: a sitting target
const RECOVER_AIR := 0.25
const COOLDOWN := 0.0  # s from the end of the recovery to the next (none, 2026-10-25; it was 3)
const PROP := 0.45  # % of a tank: the old jet dash's (an NOE kick 0.6, the spin 1.5; it was 3 for a day)
const HEAT := 20.0  # units' heat per dash, of 100 (the Developer 2026-11-17: "20% heat gain per alt dash"; was 25 from 2026-10-25;
# the usual cooling, 25/s, takes it off again in under a second: five in quick succession overheat the units)
## The AI's own pacing (not a cooldown on the move: a pilot's judgement): after a dash it doesn't go again for
## AI_GAP s unless a new emergency (a charge, a laser) calls for it, so an ACE dashes when the moment is there, not
## nonstop (_hd_think).
const AI_GAP := 2.5
const SKIM := 2.5  # m over the ground the skim holds
const SKIM_LOOK := [0.12, 0.3, 0.55]  # s ahead the skim reads the ground for rising terrain
const SHED_1 := 0.75
const SHED_2 := 0.4
const SHED_PLANT := 0.35
## The vertical dash (K_UP / K_DOWN; PilotMech._hd_vert_*): from where it is to VERT_DIST m up or down, at VERT_V,
## the units slammed to full over VERT_RAMP s (~41 g), braked at BRAKE onto the new height exactly (the brake's
## distance read off the height left, so it never overshoots). Down never under VERT_MIN_AGL m over the highest ground
## under it and ahead of it (a down dash must never drive it into the dirt); a down dash already at that floor does
## nothing (swallowed). From the legs only UP (a unit-assisted pop off a crouch); it ends in jump mode, holding there.
## Jump mode 75 m, NOE 50 m (2026-11-11; both were 100 on trial, 25 before that). A tuning const each: the Developer may try
## 50-100 in jump mode.
const VERT_DIST := 100.0  # m in jump mode (was 75; the Developer 2026-12-09: "dash down and up needs to be increased to 100m vertically") (hovering, on the units); the latch's own kick-off up sets its own
const VERT_DIST_NOE := 50.0  # m in NOE
const SPACE_DIST := 50.0  # m: Space Space in the air (the Developer 2026-11-09: over an obstacle, Alt + Space being hard to press)
const VERT_V := 120.0  # m/s (~430 km/h straight up or down, the same as the level dash; it was 50)
const VERT_RAMP := 0.3  # (it was 0.12)
const VERT_MIN_AGL := 6.0  # m: a down dash's floor over the ground (NOE's sea, jump mode's ground)
const VERT_LOOK := [0.0, 0.25, 0.5, 0.75, 1.0]  # s ahead along the horizontal speed the down dash reads the ground
const VERT_T_MAX := 3.0  # s: the burn and brake can't run longer (a load it can't lift: it's over)
const RESERVE_AI := 20.0  # % a skilled AI pilot keeps in the tanks for the way home (a green one: just PROP)


static func is_vert(k: int) -> bool:
	return k == K_UP or k == K_DOWN


## One of the four level ways (the sword's lunge ways; the latch's).
static func is_level(k: int) -> bool:
	return k >= K_FWD and k <= K_RIGHT


## The big jump's numbers (K_JUMP, PilotMech._hd_jump_step). POWERED both ways (the Developer 2026-11-11, on the first cut: "double
## horizontal distance moved and double the height, it also feels very floaty, I want us to go up fast and go back down fast"): the
## units slam to full and drive it up (JUMP_V_UP, braked at the top by the units swung over at JUMP_A_TOP so it stops at the apex),
## a bare JUMP_HANG at the top, then the units swing round and DRIVE it down (JUMP_A_DOWN, well over gravity, to JUMP_V_DOWN), and the
## retro flare at the last moment to JUMP_LAND_V on the legs. ~1.4 s up, ~2 s down, ~3.7 s in the air in all; the speed along
## (jump_vh) set so it lands ~JUMP_RANGE m on.
const JUMP_WIND := 0.32  # s crouched deep (the tell; a dash's is 0.14)
const JUMP_LAUNCH := 0.35  # s from the crouch to the climb's full speed (~50 g on the pilot)
const JUMP_APEX := 120.0  # m over where it launched
const JUMP_RANGE := 300.0  # m along, launch to touchdown on flat ground
const JUMP_V_UP := 160.0  # m/s up at the most
const JUMP_A_TOP := 125.0  # m/s^2: the climb braked onto the apex (the units swung over, driving against it)
const JUMP_HANG := 0.2  # s at the top: barely a hang
const JUMP_A_DOWN := 90.0  # m/s^2 down (gravity and the units driving it, ~9 g)
const JUMP_V_DOWN := 105.0  # m/s down at the most
const JUMP_LAND_V := 11.0  # m/s down at the touch after the retro (LAND_SAFE 17: a hard plant, no damage)
const JUMP_RETRO := 160.0  # m/s^2: the retro flare lights when it needs this much (~16 g) to land at JUMP_LAND_V
const JUMP_FLARE_H := 110.0  # m/s^2: the flare brakes the speed along too (to JUMP_TOUCH_H at the least), so the plant isn't an 80 m/s skid
const JUMP_TOUCH_H := 20.0
## THE LANDING READ (retrojump, a player's report 2026-12-21, "alt+space appears to NOT retrograde burn when nearing the ground ...
## this cripples your legs"): the flare fired, but on an upslope what goes into the ground's normal is the speed along too (a 35 deg
## hillside met at 60 m/s along: 41 m/s into it, the legs half gone), and it read the ground only 12 m on (a step up under the end of
## the flare met at 60 m/s down). PilotMech._hd_jump_read reads the ground along the flare's own run (jump_run) and the slope there:
## up a slope the flare brakes the speed along to jump_s_ok (JUMP_TOUCH_N into the ground at the touch, under LAND_SAFE 24), at up
## to JUMP_FLARE_HMAX, and lights earlier when that needs it. Flat or falling ground: the flare as it was.
const JUMP_TOUCH_N := 17.0  # m/s into the ground's normal at the touch on an upslope
const JUMP_FLARE_HMAX := 300.0  # m/s^2: the most the flare brakes the speed along with (as the vertical's own cap)
const JUMP_HOLD_MARGIN := 3.0  # m: broken off in the dive, jump mode must be able to stop it this far over its floor (PilotMech._hd_jump_room)
const JUMP_BRACE := 0.6  # s braced after the plant: a sitting target
const JUMP_PROP := 1.6  # % of a tank (~3.5x a dash: the units flat out both ways for ~3.5 s)


## The big jump's vertical speed, a step (st: {"ph": 0 up, 1 the hang, 2 driven down, 3 the retro flare; "t" s since the launch;
## "th" s hung}; y m over where it launched; h m over the ground under and just ahead; vy now; k the units' output). Returns the
## new vertical speed and moves st on. Shared by PilotMech._hd_jump_step and jump_vh()'s flight, so the range is what's flown.
static func jump_vy(st: Dictionary, y: float, h: float, vy: float, dt: float, k := 1.0) -> float:
	st["t"] = float(st.get("t", 0.0)) + dt
	var lv := JUMP_LAND_V
	match int(st.get("ph", 0)):
		0:
			var rem := JUMP_APEX - y
			var want := minf(JUMP_V_UP * k, sqrt(2.0 * JUMP_A_TOP * maxf(rem, 0.0)))
			var t := float(st["t"])
			if t < JUMP_LAUNCH:
				want = minf(want, lerpf(7.0, JUMP_V_UP * k, t / JUMP_LAUNCH))
			elif rem <= 0.3 or want < 1.0:
				st["ph"] = 1
				st["th"] = 0.0
				st["t_up"] = t
				return 0.0
			return want
		1:
			st["th"] = float(st["th"]) + dt
			if float(st["th"]) >= JUMP_HANG:
				st["ph"] = 2
				st["t_top"] = float(st["t"])
			return 0.0
		2:
			var v := maxf(vy - JUMP_A_DOWN * k * dt, -JUMP_V_DOWN)
			if v < -lv:
				var need := (v * v - lv * lv) / (2.0 * maxf(h - 0.4, 0.3))
				if need >= JUMP_RETRO or _jump_h_need(st, v, need) >= JUMP_RETRO:  # (up a slope: lit when the speed along needs it too)
					st["ph"] = 3
					st["tv"] = (-v - lv) / minf(need, 300.0)
			return v
		_:
			if vy < -lv:
				var need := minf((vy * vy - lv * lv) / (2.0 * maxf(h - 0.4, 0.3)), 300.0)
				st["tv"] = (-vy - lv) / maxf(need, 1.0)  # (s the flare has left: the speed along is braked to its own end by then)
				return minf(vy + need * dt, -lv)
			st["tv"] = 0.0
			return -lv


## The climb's launch speed (for the kick's G), and the speed along for the range (m/s): flown on flat ground with jump_vy.
static var _jump_vh := -1.0
static var _jump_air := 0.0


static func jump_vy0() -> float:
	return JUMP_V_UP


static func jump_vh() -> float:
	if _jump_vh < 0.0:
		_jump_vh = 80.0
		for i in 6:  # (the flare's brake isn't linear in the speed: a few rounds)
			_jump_vh *= JUMP_RANGE / _jump_fly(_jump_vh)
	return _jump_vh


## The speed along a step: up to vh over the launch (from v0), held, braked by the flare (ph 3): to JUMP_TOUCH_H at JUMP_FLARE_H,
## and up a slope (st["s_ok"], the landing read's) to that by the time the vertical flare is done (st["tv"]), harder if it must.
static func jump_h(st: Dictionary, s: float, vh: float, v0: float, dt: float) -> float:
	if int(st.get("ph", 0)) == 3:
		var s_ok := float(st.get("s_ok", JUMP_TOUCH_H))
		var a := JUMP_FLARE_H
		if s_ok < JUMP_TOUCH_H and s > s_ok:
			a = clampf((s - s_ok) / maxf(float(st.get("tv", 0.0)), dt), JUMP_FLARE_H, JUMP_FLARE_HMAX)
		return maxf(s - a * dt, minf(s, s_ok))
	st["s"] = s  # (for the flare's lighting up a slope, _jump_h_need)
	return lerpf(v0, vh, clampf(float(st.get("t", 0.0)) / JUMP_LAUNCH, 0.0, 1.0))


## The flare's brake on the speed along (m/s^2) to bring st["s"] down to st["s_ok"] in the time the vertical flare would take from v
## at `need`: 0 on the flat or falling ground (JUMP_FLARE_H's own brake is the flare there, as it always was).
static func _jump_h_need(st: Dictionary, v: float, need: float) -> float:
	var s_ok := float(st.get("s_ok", JUMP_TOUCH_H))
	var s := float(st.get("s", 0.0))
	if s_ok >= JUMP_TOUCH_H or s <= s_ok:
		return 0.0
	return (s - s_ok) / maxf((-v - JUMP_LAND_V) / maxf(minf(need, 300.0), 1.0), 0.05)


## THE LANDING READ, a step of the dive and the flare (PilotMech._hd_jump_step): the ground along the flare's run from p (way dir,
## speed along s, vy down), the highest of it and g0 (the old look) is what the flare lands on (returned); the steepest rise along
## it sets st["s_ok"] (jump_s_ok). Terrain.normal is the one PilotMech._ground_contact takes the touch's speed into the ground by.
static func jump_read(st: Dictionary, p: Vector3, dir: Vector3, s: float, vy: float, g0: float) -> float:
	var run := jump_run(s, vy)
	var g := g0
	var rise := 0.0
	for i in range(1, 5):
		var q := p + dir * (run * 0.25 * float(i))
		g = maxf(g, Terrain.ground(q))
		var n := Terrain.normal(q.x, q.z)
		rise = maxf(rise, -(n.x * dir.x + n.z * dir.z) / maxf(n.y, 0.2))
	st["s_ok"] = jump_s_ok(rise)
	return g


## Metres along that the flare, lit now, would carry it to the touch (speed along s, vy down): what the landing read looks over
## (0.2 s more: the flare lights a tick or two on). 12 m at the least (the old look), 80 at the most.
static func jump_run(s: float, vy: float) -> float:
	var t := maxf(-vy - JUMP_LAND_V, 0.0) / JUMP_RETRO + 0.2
	var s1 := maxf(s - JUMP_FLARE_H * t, minf(s, JUMP_TOUCH_H))
	return clampf((s + s1) * 0.5 * t, 12.0, 80.0)


## The most speed along (m/s) to touch down with on ground rising `rise` m a metre the way it goes, so what goes into the ground's
## normal ((s * rise + JUMP_LAND_V) / sqrt(1 + rise^2)) is JUMP_TOUCH_N; JUMP_TOUCH_H on the flat or falling ground.
static func jump_s_ok(rise: float) -> float:
	if rise <= 0.05:
		return JUMP_TOUCH_H
	return clampf((JUMP_TOUCH_N * sqrt(1.0 + rise * rise) - JUMP_LAND_V) / rise, 10.0, JUMP_TOUCH_H)


## Metres along, launch to the touch on flat ground, at speed vh along (the airtime in _jump_air).
static func _jump_fly(vh: float) -> float:
	var st := {}
	var dt := 1.0 / 120.0
	var y := 0.0
	var vy := 0.0
	var x := 0.0
	var s := 0.0
	while float(st.get("t", 0.0)) < 20.0:
		vy = jump_vy(st, y, y, vy, dt)
		s = jump_h(st, s, vh, 0.0, dt)
		y += vy * dt
		x += s * dt
		if y <= 0.0 and int(st.get("ph", 0)) >= 2:
			break
	_jump_air = float(st["t"])
	return x


## The hard burn's speed back (m/s, along the flight's reverse) for a flight speed v0f forward: so the whole burn (up to it at
## HB_A, then back down to a stop at HB_A) puts it HB_DIST m behind where the flight would have taken it. (Over the flight: D =
## (2u^2 - v0f^2) / 2A with u = v0f + vb.)
static func hb_vb(v0f: float, a := HB_A) -> float:
	return clampf(sqrt(a * HB_DIST + v0f * v0f * 0.5) - v0f, 0.0, HB_VB_MAX)


## The way from the movement keys (fwd_in + forward, side_in + right): the stronger axis; a side key wins a tie
## (running forward and dashing aside is the common case: the fresh key decides, PilotMech._hd_input).
static func kind_of(fwd_in: float, side_in: float) -> int:
	if absf(side_in) > 0.5 and absf(side_in) >= absf(fwd_in):
		return K_RIGHT if side_in > 0.0 else K_LEFT
	if absf(fwd_in) > 0.5:
		return K_FWD if fwd_in > 0.0 else K_BACK
	return -1


## The way of a world direction relative to a hull facing `yaw` (forward -Z at yaw 0): the AI's.
static func kind_of_dir(dir: Vector3, yaw: float) -> int:
	var l := Basis(Vector3.UP, yaw).inverse() * dir
	return kind_of(-l.z, l.x)


## The world direction of way k for a hull facing `yaw`.
static func dir_of(k: int, yaw: float) -> Vector3:
	var b := Basis(Vector3.UP, yaw)
	return [-b.z, b.z, -b.x, b.x][k]


## The burn's length for way k cut so the whole run (from v0) covers about `want` m (an AI closing on a foot:
## it brakes in time), never longer than the full burn nor under a short kick.
static func burn_for(k: int, want: float, v0 := 0.0) -> float:
	var v: float = V[k]
	var fixed := (v0 + v) * 0.5 * RAMP + (v * v - END_V * END_V) / (2.0 * BRAKE)
	return clampf((want - fixed) / v, 0.15, float(BURN[k]))


## NOE (the Developer 2026-10-25, the brief widened: "ground mode and jump mode comparable ... the current Alt in jump
## flight mode is a slightly pathetic boost or dodge"): the same move flown on top of the flight. The profile is an
## EXTRA speed along the way, over what it was doing as it went (v0 = 0 in speed_at): A / D the same sideways slam as
## on the ground (~100 m across, braked back out at the end: the units swing round and kill the drift), S a retro slam
## (NOE_V[BACK] off the flight speed in the ramp, never past a stop, and it stays off), W a SURGE (NOE_V[FWD] on top of
## the speed for NOE_BURN[FWD], then let go: the drag takes it back). The tapped A / D / S kicks stay (a tap with Alt
## down is no tap); the old Alt-held blasts are retired (NOE_ALT_BLASTS).
const NOE_V := [80.0, 100.0, 120.0, 120.0]
const NOE_BURN := [0.83, 0.15, 0.71, 0.71]  # (A / D ~150 m over the flight, 2026-11-11; it was 0.28, before that 1.05)
const NOE_BRAKE_BACK := [false, false, true, true]  # (the extra braked back off at the end: the sideways ones. The W surge
# isn't since 2026-11-11 (the Developer: "forward dash that keeps the excessive speed it produces until air drag bleeds it
# off rapidly (to stop speed stacking)"): let go, and the overspeed drag (NOE_OVER_*) takes the speed over cruise off. It
# was braked straight back to the speed before (2026-10-28, "I've reached 3 km/h alt W"); the drag and the cap do that job)
## NOE Alt + W's overspeed: over the NOE top speed for the thrust (cruise ~155 m/s; boosting its own) the air drag grows
## with the excess, NOE_OVER_K * e + NOE_OVER_K2 * e^2 m/s^2 on top of NOE's own, and a surge never takes it past
## NOE_OVER_CAP over (chained W's stop there).
const NOE_OVER_K := 0.7
const NOE_OVER_K2 := 0.004
const NOE_OVER_CAP := 100.0
## NOE Alt + S, THE HARD BURN (the Developer 2026-11-11: "a HARD burn that throws you back 150m and kills your momentum, should be
## more punishing on G forces and fuel"): the units swung right round and lit flat out against the flight at HB_A (~12 g,
## sustained) till it's flying back at hb_vb() (enough that the whole burn throws it HB_DIST m back from where the flight would
## have taken it), then the same against that down to a stop: it ends with nothing along the flight, then NOE control. From
## cruise (~155 m/s) it just stops; from a near stop it's thrown ~150 m back. HB_PROP (3x a dash), HB_HEAT, the G event HB_G at
## the kick and the grey-out held flat out through it. Not cut short by a chained press until its recovery.
const HB_A := 115.0  # m/s^2
const HB_DIST := 150.0  # m
const HB_VB_MAX := 120.0  # m/s back at the most (the level dash's V)
const HB_PROP := 1.35  # % of a tank (3x PROP)
const HB_HEAT := 32.0  # (NOE's hard burn: a dash 20, the same 1.6x as before: three hard burns and a dash overheat the units)
## PLAYTEST (the Developer 2026-11-16: "stop alt giving engine heat for now, whilst i play test"): false = no Alt move (dash, hard burn,
## big jump, vertical) heats the units or stops them cooling. true puts HEAT / HB_HEAT and the no-cooling back.
const HEAT_ON := true  # (back on, the Developer 2026-11-17: "put back in the standard heat system")
const HB_G := 60.0  # g: the kick's g_event (a level dash's ~41)


## The horizontal speed (m/s) t s into the burn (after the wind-up), from v0 at the start; `burn` the hold's
## length (BURN[k] unless cut short), `k_thr` the units' output (damage, clingers). Negative: done (recovering).
## noe: NOE's tuning (an extra over the flight: v0 0).
static func speed_at(k: int, t: float, v0: float, burn: float, k_thr := 1.0, noe := false) -> float:
	var v: float = (NOE_V[k] if noe else V[k]) * k_thr
	var floor_v := 0.0 if noe else END_V
	if not noe and v0 > v * AT_SPEED_K:  # (slower at the start: the dash as ever, the retro down to END_V)
		# Dashing while already going that way fast (the Developer 2026-12-09 #14, Alt + W at 466 km/h in jump mode: "keeps cutting
		# out"): it used to ramp DOWN to V and brake to END_V, a dash that slowed you. Now it kicks AT_SPEED_KICK over the speed it
		# had (V at least), and the brake hands that speed back.
		# (2026-12-11, chained: from about V too, held the whole burn: it braked to END_V from exactly V)
		v = maxf(maxf(v, v0), minf(v0 + AT_SPEED_KICK * k_thr, AT_SPEED_TOP))
		floor_v = minf(v0, v)
	if t < RAMP:
		return lerpf(v0, v, t / RAMP)
	if t < RAMP + burn:
		return v
	if noe and not bool(NOE_BRAKE_BACK[k]):
		return -1.0  # (a surge or a retro: let go, what it made stays)
	var s := v - BRAKE * (t - RAMP - burn)
	return s if s > floor_v else -1.0


## The phase t s into the burn (BURN or BRAKE; NONE once it's under END_V).
static func phase_at(k: int, t: float, v0: float, burn: float, k_thr := 1.0, noe := false) -> int:
	if t < RAMP + burn:
		return PHASE_BURN
	return PHASE_BRAKE if speed_at(k, t, v0, burn, k_thr, noe) > 0.0 else PHASE_NONE


## Metres covered from a stand at full thrust, the brake down to END_V included (the recovery's last few metres
## not): docs, the QA's expectation.
static func distance(k: int, burn := -1.0) -> float:
	var v: float = V[k]
	var b: float = BURN[k] if burn < 0.0 else burn
	return v * 0.5 * RAMP + v * b + (v * v - END_V * END_V) / (2.0 * BRAKE)


## The kick's G on the pilot (1 g = 9.81 m/s^2): the ramp's acceleration, from a stand.
static func g_kick(k: int) -> float:
	if k == K_JUMP:
		return Vector2(jump_vh(), jump_vy0()).length() / JUMP_LAUNCH / 9.81
	if is_vert(k):
		return VERT_V / VERT_RAMP / 9.81
	return float(V[k]) / RAMP / 9.81


## The vertical dash's speed (m/s, along its way: + up for K_UP, + down for K_DOWN) t s into the burn, from v0 (the
## vertical speed along the way as it went, signed), with `rem` m left to the new height: the ramp, the hold, and the
## brake read off the height left (BRAKE onto the mark).
static func vert_speed(t: float, v0: float, rem: float, k_thr := 1.0) -> float:
	var v := VERT_V * k_thr
	var sp := lerpf(v0, v, t / VERT_RAMP) if t < VERT_RAMP else v
	return minf(sp, sqrt(2.0 * BRAKE * maxf(rem, 0.0)))


static func g_brake() -> float:
	return BRAKE / 9.81


# --- the AI's judgement (Wingman._hd_think: one rule for every wingman, every mission) ---

## How an AI pilot of skill `hd` (PILOT CLASS "hd", 0 green .. 1 the best) answers a moment that calls for the
## hard dash, per think (0.3 s): the chance it goes now. A skilled pilot goes at once; a green one late (a low
## chance a think: seconds), if at all. `urgency` 0..1: how plainly the moment calls for it.
static func ai_chance(hd: float, urgency: float) -> float:
	return clampf(hd * hd * urgency, 0.0, 0.95)


## The propellant an AI pilot of skill `hd` won't dash below (a green one burns what it needed to get home).
static func ai_reserve(hd: float) -> float:
	return lerpf(PROP + 0.5, RESERVE_AI, clampf(hd, 0.0, 1.0))


## A green pilot's bad dash (rattled: BETA close, stress up): the chance a think (a ROOKIE in the thick of it: about
## one a minute, a VETERAN one in ten minutes, an ACE practically never).
static func ai_blunder(hd: float, rattled: float) -> float:
	return clampf((1.0 - hd) * (1.0 - hd) * 0.01 * rattled, 0.0, 0.05)
