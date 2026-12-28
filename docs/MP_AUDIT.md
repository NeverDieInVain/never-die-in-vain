# Multiplayer audit, 2026-12-02 (NET_PROTOCOL 100)

Asked for by the Developer: "do a full multiplayer audit for anything not implemented yet".

A static read of the code by four helpers (player machine; BETA and world; missions and wing; lobby and base): nothing was run.
Each item names where the local code is and where the net code doesn't carry it. "High" = both ends read. Nothing here has been
reproduced in a live co-op session yet: treat it as a to-do list to confirm as each is fixed.

How co-op works, for reading the list: the host owns the BETA, the mission's beats and the base's record. A guest's rounds and cuts
reach the host as hit requests (`Swarm.hit` -> `Net.request_hit`). Two holes explain most of what follows:

- **A: host-only effects with no request.** Anything a guest does to a BETA that isn't plain damage (stun, shove, take, toss, pull off
  the hull) is behind `sw.authority` and goes nowhere.
- **B: host-only cues and lines.** A guest runs only the cue kinds in `StorySortie.CLIENT_CUES`; a radio line queued by host-only code
  is never sent unless that code also calls `Net.send_sortie_ev("say", ...)`.

## Status, 2026-12-02: the 17 of section 1 are fixed (NET_PROTOCOL 103)

The Developer: "fix all 17 in order, start with the save overwrite". One commit a fix (or a pair that share a cause). "Run" =
two processes on this machine, headless (tools/mp_test.sh); none has been played by two people yet.

| # | Commit | How | Run with two processes? |
|---|---|---|---|
| 15 | 4b081b1dd | the host's record marked foreign on a guest, never saved, own record back on leaving | self-test PASS (`--server-guard-test`); not with two |
| 1, 2 | ba6047357 | sortie events "brv" (the revived ids) and "bul" (the Laser-class made real) | 1: yes, 30 of 30 revived on the guest. 2: no |
| 3 | 081f1c286 | "heavy_go" a client cue | no (needs THE SEAWALL flown to that beat) |
| 4 | d0a2a8bf6 | the four tube cues client cues | yes to the catapult's charge at 29.6 s; the shot at 38.6 s not reached |
| 5-8 | 39b7d50d9 | a guest's close combat asked of the host: sortie event "cq" (Swarm.cq_apply) | 5 (the blade's scrape): yes. Knife, hand, parry, punch: no |
| 9 | 9069e0179 | the shield's bash, plates and brace through "cq" (ShieldBlock.cq) | the bash: yes. Plates, brace: no |
| 10, 11 | 8e7200723 | ShieldBlock.model_of knows another human's machine; SwordCqb.remote_meets | leaps sent at the guest, no errors; the outcome isn't logged |
| 12 | 62d86bc3a | one Alpha, the host's; a puppet on a guest ("alf") | the puppet made on the guest: yes. A guest fighting it: no |
| 13, 14 | e01967aa5 | a guest records its sortie, then the menu with why; the base listens for the host lost | 13: yes. 14: no |
| 16 | ce6daf2d9 | sent to Net.lobby_slot_of_host() | no |
| 17 | 6a9b73b45 | the host's salvos: sortie event "flt" (lay, burn) | the lay: yes. A burned shell: no |

New for testing: debug trigger target "guest" (the host's first other human); scenes MULTIPLAYER > mp_guest_hull, mp_guest_shield.
Still open: the limits of section 3 to confirm, and what is left of section 2 (below).

## Status, 2026-12-02 (later): section 2, what was fixed and what is left

The Developer: "fix the lesser gaps from the mp audit". NET_PROTOCOL 104.

| Fixed | Commit | How | Run with two processes? |
|---|---|---|---|
| The AI wing's calls, every story line the host says, a guest may ask CP to go home alone (never automatic: the Developer) | ef594a50d, then the wheel's | sortie events "rad", "say" (once on a guest whichever copy comes first), "solo" (the wheel's CP > BINGO / WINCHESTER / LOST from a guest: granted home alone, it was the whole flight's withdrawal) | no errors, no line twice; a wing call and the bingo order not reached |
| A guest's own tally, its blade kills, the deck landing waits for it | 8e7d925ac | "st" once a second; bit 64 of the hit request; "deck" | the tally arriving: yes. A blade kill, the deck: no |
| The chambered blade held, its walk | 84d1bb838 | the sword's progress + 2 while chambered | yes, no errors; the pose not looked at |
| A lunge's own cut, the pivot / spin cut | 095841359 | slash variants the combo doesn't use; "arc" as draw / sheathe 1..4 | no |
| A shield melted or torn off, a plate's burst | c3f623446 | shield state 3 (gone); fx "splt" | no |
| Damage wear on other humans and on the AI wing as a guest sees it | 892da13df | fx "wear" every 2 s when changed | no errors; not looked at |
| The gun arms stowing to reload, the allies' artillery felling trees round a guest | fdffc1fc7 | the pylon bit; Props._near_pilot | no |

## Status, 2026-12-02 (later still): the Developer's calls on what was left

"build everything else, every player joins as their own TSF livery and loadout, visitor should see the hosts base/world state,
base NPC's need syncing to the hosts, id also landing skids". Bingo: "allow them to radio in but not have it automatic".

| Built | Commit | Run with two processes? |
|---|---|---|
| A guest asks CP to go home alone on the wheel; never ordered | 5e374877e | no |
| Each human in its own TSF model (after its livery, Net.style_of); the intro never resumes online | 826341ee5 | no |
| A landing's skid and the vertical dash's legs on a RemotePilot | c03bb885c | no |
| Joining after the briefing began: the leader tells the newcomer the phase | 347fbf575 | no |
| The base's NPCs are the host's ("npc", "npc_say"; IsoWalker.puppet) | eedf8643a | yes: 8 of 8 (and 9 of 9) the host's puppets, no errors |
| A guest aboard gets the host's news of the sortie ("home") | 0e9d80b20 | yes: sent and taken in the base, both PASS |
| The knife, the punches, the hand's grab on a RemotePilot (19 floats on the state while on) | 9ea73dde4 | the knife: yes. Punches, grab: no |

Later the same day ("address those 4 points using your best judgement"):

| Built | Commit | Run with two processes? |
|---|---|---|
| A leader that isn't the host tells a newcomer the phase (kept till the host's prime names it) | f6aa63026 | no |
| A guest home alone at bingo is settled: safe, standing by for the host's ending | 4686f9973 | no |
| A held BETA in another machine's hand; the AI wing's shield and second sword as a guest sees them | 9c6302f25 | no |

Judged covered or left as they are:
- Flight 2's muster: the roster's walkers are the host's puppets now (eedf8643a), so a guest sees the host's muster.
- The award ceremony: shared (d0ddf6c54). A pilot home with a commendation asks the host, which calls one ceremony for everyone commended, played on every machine in the base; only the host skips it. Two processes: seen starting on both with 2 commended; its end, a watcher and the picture not checked.
- Private quarters: another pilot's room stays locked; its furniture, posters and medal case are not sent. Left.

Still left:
- The wingmates' memories of a guest.
- City traffic per machine and a pilot's car; an ordinary building's part damage per machine; the Fort-class acid cloud placed
  from the guest's own view; FIREFLIES' depot cue.
- The base: darts / arcade / steam / jukebox / cigarette for a late joiner.
