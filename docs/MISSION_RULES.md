# MISSION RULES: read before touching any mission, waypoint, objective, flight or wave

These are the Developer's standing rules. Each one has been broken repeatedly and caused the same jank again.
Any change to missions, sortie modules, story beats, flight movement, the swarm's waves or the HUD's
markers must keep every rule here. Check them against the Developer's real playtest seeds before saying it's fixed.
If a rule blocks something you need, stop and ask. Don't quietly bend it.

## 1. Waypoints and routes
1. **One authority.** There is one shared route/waypoint system. The story, sortie modules, the AI flights and the HUD
   all read the same point. Never add a second place that computes where the flight goes.
2. **No sharp turns.**
   - Every path is smooth and curvature-limited for the flight's speed, so there are no hairpins, kinks or "177° r7m" corners.
   - If the target is behind, the flight makes a wide turn at speed.
   - A waypoint the flight has already passed, or that sits beside it, is skipped, never turned back to.
3. **Right place.**
   - A waypoint sits on its real story target: the Laser-class group's current position, the line, the FARP, the convoy, the hold point.
   - It is never on a stale position, a dead or finished target, the map's centre, or inside a herd.
   - Moving targets update smoothly.
4. **Followed.**
   - The AI lead and the wing fly the path that is shown. No cutting across, lagging, wandering or taking a different line.
   - The player's HUD marker is the same point the AI flies to.
5. **Dead targets end at once.** When an objective's targets die, its waypoint clears and the mission moves on.
   Never fly the flight to something that's gone.

## 1b. LASERJAGD find and artillery (the Developer, 2026-10-25)
1. **No satellite search.** Satellites track the Laser-class area. There are no search sweeps and no fix/no-fix rolls.
2. **Reveal on fire.** Each Laser-class group is revealed the moment it fires. Waypoints go to revealed groups (nearest first), otherwise to the tracked area.
3. **Artillery always fires a mix of AL and HE**, on every zone and grade. No "no artillery" roll, no AL refusal.
4. **AL rounds are real shells** (the Developer, 2026-10-26; Allies.fire_al): fired from the guns, the Laser-class
   shoot many down (an early, scattered burst where each was hit), and only clouds that really form over or near a
   group blind it. No chaff appears without a round fired. THE AL AUDIT.
5. **The lead flies to the marker** (THE ONE POINT, `"to": "@waypoint"`): on a Laser-class beat the lead's point is the
   HUD's tracked / revealed marker; the PLACE AUDIT fails her point more than 300 m off it.

## 2. Speed: never slow down near BETA
1. In NOE, near or over BETA (within about 400 m, or anything under the path), AI flights keep **full cruise speed**.
   Nothing may brake them there:
   - not turns (the radius grows instead);
   - not radio orders, beat changes or order holds;
   - not "easing in", formation catch-up or "holding position".
2. **Waiting near BETA with no line to hold means orbiting at speed.** Never hover or stop in a herd.
   **A defended line hold means positions, not orbits** (the Developer, 2026-10-26): when the flight reaches a line
   for a hold, a defence or to sit out the bombers, it takes up firing positions along it (scripts/line_posts.gd,
   one shared system): spaced out along the trench, behind or over it, facing the threat, low on the jump units or
   on the legs where the line's own defences cover them, firing at the waves; a post the BETA reach steps back, and
   a line overrun is given up for the fight round the lead. THE LINE AUDIT fails a wait spent circling off the posts.
   The NOE transit rule above is unchanged: nothing slows a flight on its way there.
3. Slowing down is allowed only in clear airspace: landing at a ring position or a FARP, with no BETA near.
4. The herd guard makes flights faster or higher, **never slower**.
5. Whenever the lead is slower than its leg's pace, the HUD shows the reason (LEAD: …). An unexplained slowdown is a bug.
6. **Sharp combat turns are allowed** (the Developer 2026-11-07: "they can hairpin if the situation is suitable, use q+D,
   double S to brake, alt + dash as well, depending on their skill, so they dont just fly around in big looping arcs all
   the time"). A deliberate brake-pivot-dash is a manoeuvre, not a slowdown: quick and committed (seconds), with the
   player's own moves and costs (the rotation burn, the brake, the hard dash), better and sooner the more skilled the
   pilot. It never becomes the wing sitting slow in a herd: transit and holding still keep full speed (2.1, 2.2). The
   banned hairpin stays the route's own corner (1.2). Where it lives: `Wingman._move_limits` (THE TURN BURN),
   docs/wing_ai.md.

## 3. Waves and BETA mix
1. **Destroyer-class:** a handful (about 2–5) in a normal wave, a general attack. A big Destroyer charge or wall is an
   **occasional set-piece**, at most one per sortie at the higher tiers. Never every wave.
   Exception, REFUGEE (NEW) at A/S (the Developer 2026-11-02): up to two walls, spaced out, never two at once
   (the second only after the first is resolved and at least 3 min after it arrived; docs/missions/minato_evac_design.md).
2. **Spread the attention.** Destroyers and the mass press the wave's objective (the line, the town, the route).
   Only those near a target peel off. The player is never a magnet for every BETA.
   **Exception, Destroyer-class near a pilot** (the Developer 2026-11-02, report #5 "destroyers here not moving", asked
   whether idle Destroyers in a standing herd should mill about or come at you: "More chase me"): the attention budget
   lets more Destroyer-class go for each pilot (Swarm.ATTN_CAP's Destroyer row 2 / 4 / 4 / 3 / 3 by how exposed the
   pilot is, x1.5 from a herd at rest), on the move too, while the pilot is within their reach. One shared cap, every
   mission; the other classes' caps are unchanged.
3. **Fair arrivals.** BETA arrive visibly, over the horizon, or with a clear tell. Nothing pops in close.
4. **Keep the pressure, change the mix.** Keep it hard by shifting numbers to the smaller classes.
   Don't fill the screen with Destroyers.
5. **No stalled BETA.** Run with `--stall-watch`, and the soak must stay at 0 flags (docs/swarm_bugs_2026-10-25.md).
6. **Dispersed BETA layout: OPERATION: BEACHHEAD is the reference** (the Developer 2026-11-05: "the hive mision is
   AMAZING right now, the dispersed beta layout is exactly what ive been after without realising").
   - BETA are spread across the ground the way BEACHHEAD (hive_landing) spreads them, not packed into one blob or one line.
   - Before laying out BETA for any mission, copy BEACHHEAD's approach first: the recipe is "How the BETA are spread"
     at the end of docs/missions/hive_landing_design.md.
   - Don't tidy it into fewer, denser groups as a default.
   - **Dense herds are still a tool.** Use them on purpose, where they suit the story or the moment, to raise the
     pressure: a charge, a breach, a set-piece. Dispersed is the baseline; dense is the deliberate spike.
   - **Why it works** (the Developer): it's harder and more fun. Your shots don't kill hundreds because the BETA aren't
     clumped. You can whizz through the herds and dodge round them, hunting for priority targets.
   - **Not yet for LASERJAGD:** leave it as it is (see its balance lock).
   - **THE SEAWALL** (the Developer 2026-11-06): its waves come in BEACHHEAD's wide ellipses too (420 + 60 i x 240 + 30 i), with
     a dense Destroyer pack as about one wave in four. No thin layer: its BETA come out of the sea.
   - New missions and reworks default to this layout. Ask first before changing an existing mission's layout.

## 4. Hold-the-line and support
1. A timed hold is about **2 minutes** (2:00 at C/B, 2:15 at A, 2:30 at S).
2. **Backup TSFs come** inside the hold, early enough to matter, at every grade except S.
   Exception: when the mission already has a second flight (8 TSFs, as in LASERJAGD (NEW)), the backup is
   **on call**: only sent if the TSFs left on the line are down to 4 or fewer (the Developer 2026-10-30;
   relief.json `send_at_alive`).
3. **The line must still exist.** Plenty of smaller BETA come at it to shoot. Never a wall of Destroyers that overruns
   it with nothing for the player to do.
4. **Resupply is reachable** in the hold (canisters, a FARP, the convoy), and the AI uses it too.
5. **The convoy is not ambushed every time.** Ambushes are occasional, varied and placed with story logic.
   A convoy behind a held line is never ambushed out of nowhere: only a wave that breaks through the line goes for it
   (the Developer 2026-10-29).

## 5. AI wing behaviour
1. **Out of ammo:** rearm, climb out of reach (when there's no laser ceiling) or withdraw. Never idle on the ground.
2. **Radio first:** the AI reacts only after a radio order finishes, after a human beat. Only emergencies are instant.
3. **One fate per pilot:** ejected or killed, never both.

## 6. Process
1. **Shared systems only:** one shared system per behaviour. Never per-mission copies.
2. **Prove it:** every fix to the above comes with an audit or QA job that fails on the old behaviour
   (PATH / SLOW / FOLLOW / PLACE audits, the Destroyer cap, STALL WATCH).
3. **Use the Developer's seeds:** replay the seeds from their playtest reports
   (`%APPDATA%/Godot/app_userdata/NDIV/player-debug/`). Read the log's "lead path: corners" and "lead pace" lines.
4. **Don't make it easier:** the game is hard, not a power fantasy. Fix stupidity (stalls, hairpins, missing support),
   not difficulty.
5. **Writing:** natural, full speech; 1998 setting; never "nest"; no G-bombs.
