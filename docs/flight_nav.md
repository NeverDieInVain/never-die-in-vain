# The flight's movement layer (scripts/flight_nav.gd)

The Developer, 2026-10-23: *"make sure things like 'movement between waypoints' behaviour is covered by a
universal architecture that each mission uses, rather than each mission having their own set of rules, it's a
nightmare debugging it otherwise."*

## The split

| The mission says (WHERE / WHAT) | The layer does (HOW) |
| --- | --- |
| the leg's end, its via points, the beat's pace | the curved route (`FlightNav.Path` over `FlightPlan.route`), the point ~1 s ahead she steers for, vias passed at their apex |
| whether `to` is a **stop** (a leg's end, a follow post, a wait short of the wave) or a point she flies through / fights at | the herd guard: a stop on a herd moves out to the 450 m standoff (`hg_to`) |
| the speed it wants | the herd floor (never under 85 m/s at NOE over a herd unless braking into the leg's end), the 22 m height over one (under the laser ceiling) |
| the job's point (a ring's group, an element's job, the relief's line) | the frame: lerped velocity, a banked turn at speed (36 m/s², free within two turning circles of the end), the climb at 30 m/s, the formation's heading (the way she's really going) |
| an order is being said (`OrderPace`) | `coast()`: she carries on as she was, braking if told, never below the herd floor |
| a ring's group and standoff | `ring_post()`; closing on it `ring_speed()`: the transit pace at NOE while far off, the ring's own pace only by its post (2026-10-24 #3) |
| a timed rush (the reinforcements) | `rush()` |

Every flown point is a `Story.Lead`; its layer is `lead.navi(prefix, who)` (made on first use, one per point,
so the guard's state, the height and the log lines belong to that flight).

## Who uses it

| Mission / flight | Point | Calls |
| --- | --- | --- |
| Story missions, LASERJAGD, SEARCH AND DESTROY, REFUGEE, THE CAPTAIN'S WING (the player's flight) | `Story.lead` (`Story.nav`) | `Story._move_lead`: picks `to` / speed per lead mode (route, hold, fight, ring, cover, detour), then `nav.guard` (via `_hg_tick`), `nav.climb`, `nav.floor_speed`, `nav.steer`; ORDER PACE `nav.coast`; the curved route `Story._lp` (a `FlightNav.Path`) |
| SEARCH AND DESTROY's hunt (`scripts/sortie_hunt.gd`) | the story lead | only WHERE: `_set_lead` route / ring and its points; a pilot-only detour (the hunt marker) leaves the herd guard on |
| THE OTHER FLIGHT (`scripts/other_wing.gd`) | `OtherWing.lead` | `_fly(to, speed, dt, noe, stop)` -> `nav.fly`; its order beats `nav.coast` |
| THE RELIEF FLIGHT (`scripts/relief_flight.gd`) | `ReliefFlight.lead` | `_fly` -> `nav.fly` (the post is the line it fights for: not a stop) |
| A second element (REFUGEE `evac.gd`, THE CAPTAIN'S WING `captain_element.gd`) | the element's point | `WingElement.fly` -> the point's layer (jobs are fights: no standoff) |
| The reinforcements (`Story._move_rescue`) | `Story.rescue_lead` | `nav.rush` |
| LASERJAGD (NEW) (the lead mode `"plan"`, docs/laserjagd_v2.md) | `Story.lead` | `Story._plan_move`: the target plan `FlightRoute` (`scripts/flight_route.gd`: from her pose to the live target through the shared `FlightPlan.route`, drawn on the HUD from the same route; the audits are FlightNav's), then `nav.steer` / `nav.climb` / `nav.guard` as ever |

The wingmen fly their slots off whichever point `Story.leader_for` gives them (`scripts/wingman.gd`); a
wingman whose slot has stopped with BETA in reach fights instead of hovering (`Wingman.HERD_FIGHT_N`).

## Plugging a new mission or flight in

1. Make (or reuse) a `Story.Lead` for the point; hand it to its wingmen through `Story.leader_for`.
2. Every frame, decide WHERE (`to`), how fast, NOE or on the legs, and whether `to` is a stop; call
   `lead.navi("TAG", "who").fly(to, speed, dt, noe, agl, k, pad, stop, face, tag)`.
   For richer control (your own path, pace or ring) call `guard` / `climb` / `floor_speed` / `steer` the way
   `Story._move_lead` does.
3. While an order is being said, `nav.coast(dt, brake)` instead (ORDER PACE: the wing never moves on an order
   before its words are over; emergencies are instant: just don't coast).
4. Don't write your own velocity / position integration for a flight point.

## The resupply approach

WHO is low and WHAT a supply holds stay the mission's (REFUGEE's ammunition truck: `Evac`; the reloading frame
and the supply drops: `Resupply`). Going there and back is shared:

- AI wingmen: `FlightNav.Rearm.send(w, spot, face, by)` moves her post to the supply (her old post and facing
  kept), `Wingman.rearming` puts her in jump mode to walk / hop there and fight on the way, even on a follow
  stretch; `Rearm.back(w, why)` returns her (unless the story gave her a new post meanwhile); `Rearm.tick()`
  drops the dead and sends back anyone out over 75 s. The frame's bays and the REFUGEE truck both use it (the
  truck used to top a wingman up from 1600 m away without her going anywhere; now she walks to it, stands
  beside it 5 s, at most two at a time, never while BETA are at the truck).
- The supply canisters (2026-10-25, the Developer's LASERJAGD report #9 / #10): `Resupply._ai_drops` sends a
  wingman of the flight that needs it (the frame's rules; dry, even in the fight) to the nearest landed canister
  within 1500 m with something in it she can use, one a canister, never one a human's at (`Rearm.send(..., "canister")`);
  standing at it she opens it, and goes back once loaded, the canister's empty or gone, or on the timeout.
- THE DRY RULE (`Wingman._dry_think`, every mission's AI wing): out of rounds means rearm or disengage, never stand
  there. Sent to a supply: she goes. A sword: she fights with it (MeleeAI's own rule). Otherwise, under an open sky
  (the Laser-class ceiling 56 m up or more, or none: the lasers dead) with the tank over 20 %, she holds her place in
  the fight 50 m up on the units, over every BETA's reach; else she withdraws on the deck (the retreat, not a crack)
  till a supply sends her, she has rounds, or the flight's moving again. Her "I'm out of ammo!" first. Log: DRY.
- The test autopilot: `Story._rearm_spot()` (the supplies' own rules) and `Story._ap_rearm()` (in at NOE from
  over 700 m, then on the legs, standing beside the truck or walking onto a bay's mark), in follow, fight and
  stand beats alike (it only rearmed in a fight before, so a dry test pilot on a follow stretch never got to
  the truck: refugee_coast_ship withdrew winchester).

## The herd audit

`FlightNav.Audit` (on in every automated run, `--herd-audit` otherwise): HERD AUDIT PASS / FAIL at the end of
the run. No AI wingman of the player's flight slower than 12 m/s with 15+ BETA within 120 m for more than 4 s
while the flight is on a follow stretch (the flight's mode now: a cue's or the hunt's `fight` is a fight, not a
follow); the lead's turns on a route at speed at most 5 g. `Story._herd_audit` feeds it; another flight can keep
its own `Audit` and `sample()` it the same way. DRY AUDIT PASS / FAIL beside it (`dry_report()`): in any beat, no dry AI
wingman (no rounds) standing on the ground (under 4 m, slower than 12 m/s) with 5+ BETA within 120 m for more than
4 s, unless she's on her way to a supply or at it; the line names who ran dry.

## Routes: curvature-limited, one authority (2026-10-25)

The Developer 2026-10-25 #11: *"flights going over angular waypoints and getting MUGGED because they slow down. A) we
shouldn't HAVE angular waypoints, that was requested dozens of times, B) they SHOULDN'T SLOW DOWN."* Rules:
docs/MISSION_RULES.md sections 1, 2 and 6.

**Where the hairpins came from.** `FlightPlan.route` filleted every corner with the widest arc that fitted half of
the legs beside it and the corner's cut cap. Nothing set a minimum: a doubled-back corner (the find stage's sweep end
-> the approach back east, push turn points 300 m apart) got an arc of 7-40 m radius, i.e. a 177° reversal on the
spot, logged as `177° r7m`; a corner under 6° or with a short leg stayed a kink (`5° SHARP`); a target more than 165°
behind got no opening turn at all. On top of that `FlightNav.steer` let her turn *freely* within two turning circles
of the leg's end (~1.1 km at 145 m/s), so the AI snapped round every waypoint, and the other flight flew
point-to-point with that same free turn (its 2026-10-25 #10 losses).

**Now** (`FlightPlan.route(points, caps, head, speed, keep)`): no turn tighter than `turn_r(speed)` = v² / A_PATH
(32 m/s²: ~660 m at 145 m/s, ~450 m at 120). Each corner is a fillet of at least that radius inside the corner or, if
it won't fit (short legs, a doubled-back corner, its cap), it's flown through and the turn comes after it at
`turn_r`; every leg starts with a Dubins turn off the way she's really going. A via beside her inside her turning
circle (or the first one more than 100° behind) is skipped, never turned back to; the beats' "to"s (`keep`) and the
end are never skipped. NO LOOPS (the Developer 2026-10-25: "constantly putting circles beneath the waypoint arrows"):
the turn onto a point is the shorter of the two that work and never over 270°; a must-reach point beside her inside
her turning circle is a teardrop (on past it, then the one wide turn back at speed), never the long way round. Stops
(a 0 cut cap: a landing) are the only sharp corners. `steer` turns on the spot only under 30 m/s. The HUD's plan draws
no ground rings under turn points any more: one subtle ring at its end, only while the flight waits there orbiting.

**One route authority.** Story builds the route once (`_lead_path_build`: `_route_chain` -> `FlightPlan.route`), the
lead flies it (`FlightNav.Path`) and the HUD's plan draws that very route (`set_plan(..., rt_in)`), redrawn from where
she is when she re-plans (at most every 2 s, a held-back one as soon as it may) and when an order's words are over.
The other flight flies its waypoints through the same builder (`FlightNav.fly_route`), so do its way out and its way
home. LASERJAGD (NEW)'s target plan (`FlightRoute`, the lead mode "plan") builds through it too (its own arc builder
and audits folded in, 2026-10-25). A waypoint on a BETA group resolves on its LIVING BETA, and off a dead group at once
(the beat's other "cleared" groups, else the lead: `Story.wp_spec`), for the HUD and the flight alike.

**No slowing near BETA.** `guard()` sets `hot` (3+ BETA within 650 m of her or of where she'll be in 2.5 s; the
audits use 400 m). Hot at NOE, `steer` floors her at HOT_V (115 m/s) and lifts the step cap: a stop or a hold there is
an orbit round the point at speed, a turn widens instead of braking. `coast()` (ORDER PACE) doesn't come off the
power while hot; a lead stood on the legs in among them lifts at once when the next leg is NOE. The other flight
covering a mate with BETA in reach circles over them at NOE instead of setting down. Slower only in clear airspace.

## The flight audits (tests: on in every automated run, `--flight-audit` otherwise)

| Audit | Checks | MISSION_RULES |
| --- | --- | --- |
| PATH AUDIT | every route a lead is given has no turn under v² / 40 m/s² for its speed (`FlightPlan.min_radius`: kinks count as ~0 m); every flown point at NOE over 60 m/s turns at most 40 m/s² | 1.2 |
| SLOW AUDIT | no flown point at NOE under 100 m/s with 3+ BETA within 400 m (or under her path) for over 2 s | 2.1, 2.2, 2.4 |
| FOLLOW AUDIT | a lead never 200 m+ off her own route / the plan shown for over 5 s; no AI wingman on a follow stretch 900 m+ from her lead for over 15 s | 1.4 |
| PLACE AUDIT | a waypoint on a BETA group is within 450 m of its living BETA, never on a group that's all dead for over 6 s; the plan shown passes within 150 m of the lead's point; a target plan's end within 150 m of its live target (3 s), a dead target's waypoint gone within 2 s | 1.3, 1.4, 1.5 |
| LOOP AUDIT | no route leg whose net heading change is over 300° (a loop); no ring drawn on the ground outside a hold's orbit | 1.2 |

QA: `flight_audit_*` jobs in tools/qa_sweep.py (the Developer's rolls, the 2026-10-24 / 25 ones, S&D on each zone);
every other sortie job prints the same verdicts and fails on a FAIL line. `--pathlog`: every lead route's points
(PATHLOG) and her track (LEADPOS), for plots (deliverables/flight_paths).

## The lead's pace, explained

Whenever the player's flight lead is slower than her leg's pace (or holding) the reason is on the HUD under
FORMATION LOCKED (`Story._lead_why` -> `hud.lead_pace`: HOLDING OFF THE HERD, EASING IN, HOLDING SHORT, ORDERS
COMING IN, WAITING FOR YOU TO CATCH UP, ON THE LEGS: INTO THE FIGHT, HOLDING POSITION) and in the log
(`STORY t lead pace: ...`). `Audit.pace()` (LEAD PACE AUDIT PASS / FAIL at the end): the lead under 50 m/s over 500 m
from her point with no reason given for over 6 s is a bug. A route leg the mission set slower than 50 m/s on
purpose (THE MINAMIDA LINE's 45 m/s walk along the line) is its own reason: there only under 80% of the leg's pace counts.

## Logs

`<TAG> t herd guard ON/off: <who> over / clear of a herd (...)`, `<TAG> t herd guard: <beat>'s stop (...) is on a
herd: <who> waits at the standoff (...)`, `STORY t herd audit: ...` (with the wingman's state), `STORY t lead
path: ...`. Tags: STORY (the player's flight, the reinforcements), OTHERWING, RELIEF, ELEMENT.

## The wingman's own evasive moves (the layer under this one)

The flight point says where to go. How each wingman dodges on the way is shared by every mission too, in
`scripts/wingman.gd`:

- the Destroyer-class read (`_dz_read`);
- the quick dashes (`_qd_combat`);
- the HARD DASH (`_hd_think`, with `HardDash` and its skill rule: docs/hard_dash.md).

A mission never calls these. They read the wingman's own situation and PILOT CLASS.

ORDER PACE applies as above: a non-emergency hard dash (the lunge in, a green pilot's blunder) waits on `go_delay`.
The emergencies (a charge, a swarm, a laser) are instant.
