# Relief flight: last man standing (design, not built)

The Developer's idea, 2026-10-22: "if you are the last man standing during a mission, unless it's S class, CP may get authorisation to despatch a 2nd flight to help you out."

**Status:** written up, to build **after the performance work and the friends' multiplayer release**.

**Built already (2026-10-22, a different case):** the relief for LASERJAGD's hold after the hunt (HELP THE LINE, the HOLD exit), the Developer's notes 2026-10-22 #5. `scripts/relief_flight.gd` and `data/sorties/laserjagd/relief.json`: a scheduled flight of four (slots 25-28) with a per-grade ETA, delay, a machine short, or none at S. The last-man-standing relief can reuse its spawn, flight and on-station code.

**And the timed holds (2026-10-25):** the Developer's LASERJAGD report #9 (grade B, the SHOT DOWN exit: "NO TSFs deployed to also help us"). The relief only ever came in HELP THE LINE and the retired HOLD exit; the exits that really hold the line on a clock (SHOT DOWN, DELAYED, RESUPPLY FORWARD) had none. Their hold beats now cue `[0, "relief", "role:front.hold", "role:front.approach", "timed_hold"]`: the profile `timed_hold` in relief.json puts the ETA inside the hold, the HUD shows it beside the TIME (`TIME 1:40   RELIEF 0:45`), and on station CP says `st_sj_cp_relief_join` (the flight stays on the line with them till the carpet; "pull back" would be wrong). Report #16 the same day (coast A: "it shouldn't be FOUR minutes ... send some backup TSFs"): the holds are about two minutes now (sortie.json `hold_timer`: C and B 2:00, A 2:15, S 2:30; DELAYED's slip 1:00-1:30), and the relief arrives early in them (C 65-80 s, B 70-90 s, A 85-105 s, never held up; CP's `st_sj_cp_relief_1` / `_2`); S gets none, and CP says so. A relief not there when the flight leaves the line stands down. The same hold beats got a supply drop on the flight 10 s in where the roll has guns, and SHOT DOWN's convoy is called as the fall-back starts.

## The rule it must keep
NDIV is hard and punishing, not a power fantasy. The relief flight is a **lifeline that is often refused and never free**. A guaranteed rescue would turn every lost wing into a reset button, so it must not be one.

## Trigger
- Every other pilot in the player's flight is dead or withdrawn, and the player is still alive in the AO. In co-op, this means every human and AI in the flight except one pilot.
- The mission is not S-class, not a story mission, and has no `no_relief` flag:
  - FIREFLIES always has `no_relief`, because everyone dies there.
  - Any mission where the story says nobody is coming also has it.
- Once per sortie.

## The request
1. A short beat after the last wingmate falls (the radio rule: the line finishes, then a human pause). CP calls it: *"All callsigns down… stand by, requesting relief."*
2. Command decides. The chance of yes is weighted by:
   - **theatre pressure:** the mission tier/threat, and whether other flights are committed (zone and campaign state);
   - **Laser-class still up:** relief is likely refused while the laser umbrella stands;
   - **distance from friendly lines and remaining mission time;**
   - **the player's standing:** a small factor at most.
3. **Refused (often):** *"Negative. All flights committed. You're on your own. Withdraw if you can."* The refusal is part of the drama.
4. **Approved:** *"Relief flight inbound, ETA 90."* The ETA is 60–120 s, shown as a countdown on the HUD. The player must survive alone until then.

## The relief flight
- A normal AI flight of 4, built on the existing independent second-wing system (the wing that pushes its own point). It has its own callsign, its own livery and generated pilots.
- It arrives from friendly lines on a real route. It can be intercepted, lased or overrun on the way in, and it can die. Nothing about it is scripted to survive.
- On arrival it forms on the player and the player can give it orders. It either helps finish the objective or covers the withdrawal.

## The cost
- **Grade:** capped. The result is "RELIEVED", at best B tier or a pyrrhic victory.
- **Debrief and sortie history:** "relieved by <callsign> flight", plus any relief pilots lost. Their deaths count in the fallen records and memories, the same as the player's own wing.
- **Standing:** optional, a small hit to the player's standing or a CP remark at the next briefing.
- **Rewards:** reduced, the same as a pyrrhic victory.

## Co-op
- **Host-authoritative:** the request and the roll happen on the host.
- **Who it applies to:** when only one player is left alive, the relief comes for them. Dead players spectate as usual.

## Lines needed
- **CP:** request, refusal (2–3 variants), approval with ETA, "relief on station".
- **Relief lead:** inbound, contact, "on your wing", and a loss call.
- **Player:** optional replies through the radio wheel (see the bark wheel work).

## Open questions for the Developer
- Should the player be able to *decline* the relief, for pride?
- Should a refused request ever be re-asked later, for example after the lasers fall?
