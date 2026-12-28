# INTERCEPT: TSF against TSF

## As built (2026-11-22)
- **Template** `intercept` ("INTERCEPT"), sortie type `intercept` (data/sorties/intercept/), written by `tools/sortie/gen_intercept.py`
  (lines in `gen_intercept_lines.py`). Re-run it; never hand-edit its JSON.
- **THE TSF FIGHT** (`scripts/tsf_fight.gd`, class `TsfFight`): the shared system. A mission's story `tsf_fight` block (built up by
  the packs: SortieGen merges each pack's `tsf_fight` over the last) makes it; StorySortie owns it (`fight`), passes it cues and
  until conditions and ticks it.
  - Their machines are Wingmen in slots 31-42 (`TsfFight.owns`), `hostile`, unmarked dark grey, flying behind their own Lead
    (Story.leader_for) until the fight.
  - In the fight every hostile and every AI wingman of the flight is driven by it: SimBout's cat and mouse (strike / break /
    sneak / hunt) on open ground, line of sight over the terrain and the buildings (`Wingman.los_exact`).
  - Every round of the sortie is tested against the other side's machines (`Weapons._spawn` tags it, `_tracer_step` asks
    `TsfFight.step_round`): real damage on the part it met. Theirs through `Wingman.take_damage("tsf_round")`, ours through
    main's `_on_swarm_hit` (your sword/shield defences apply; a human wingman by Net). Death cause "SHOT DOWN: HOSTILE TSF".
  - Your reticle converges on them, IFF ignores them, the HUD marks them red, they're off the roster.
  - Half destroyed or their leader down: the rest break for their `flee` point; 3.5 km clear of all of us, gone (escaped).
- **Rolls:** START s / sw / se; STRENGTH four / six / eight; QUALITY green / regular / elite; TWIST none / second (four more at
  90 s, off a flank) / noise (a BETA pack of 140 drawn in at 75 s) / runner (their leader breaks alone at 60 s); MAIN run (north
  out of KAMIOKA for the passes, 200 km/h, moving once you're 7.5 km off; through the passes uncaught = failure F) / cache (landed
  at NISHIHARA) / bait (on KAMEYAMA KNOLL, jumping you at the basin). 324 combinations validate.
- **Endings:** A all down, B they broke and some got away (both success), F the run escaped, X withdrawn.
- **Lines:** 47 st_ic_* (CP, the flight, HX the unlisted leader: speaker "UNKNOWN", portrait assets/portraits/unknown.png, static
  and "NO IFF") and 5 ic_b_* briefing pieces, **unvoiced** until the Developer approves.
- **Tests:** debug scenes play_intercept, intercept_cache, intercept_bait; `--tsf-log` (every 10 s: modes, torsos, rounds and hits
  each side), `--tsf-watch` (you out of it, the AI sides fight).

## Known gaps
- ~~Multiplayer guests~~ DONE 2026-11-23: puppets on guests, a guest's hits to the host (tools/sortie/intercept_coop.py passes). Story calls are CP's (01 may be a human).
- ~~Movement is positional~~ DONE 2026-11-23: THE TSF FIGHT IN THE AIR (scripts/tsf_air.gd): firing passes at NOE speed, extend / turn,
  pursuit, popping over cover, a flat-out escape; each machine picks ground or air from the fight (story "style": mix / ground / air).
  Locked on and hit: chains of 2-5 dashes by class; shooters track a target's velocity with a lag and lead each burst with an error.
- **Balance (2026-11-23, AI only, six regulars vs three AI wingmen):** kills from ~27 s, the leader down, the break, a pursuit at
  ~970 km/h, 4 down and 2 escaped by 92 s. Not yet flown by the Developer; DMG_ROUND 6, BURST 10, REACT / TRACK / LEAD_ERR by class.
- Their pilots fight with guns only: no swords yet (MeleeAI hostiles exist, melee-only; not wired here).
- Trucks / cargo were left out of the draft's "convoy" (the run north replaces it).
- No kill credit in the debrief's tallies for TSF kills.

Status: BUILT 2026-11-22 (the Developer: "work on a TSF vs TSF mission where we intercept rebel forces / unlisted black
ops TSFs up to no good etc", then "dont stop to ask just get it done"). Read docs/MISSION_RULES.md first. Shared systems
only: SortieGen (rolls), SortieGrade (the hidden grade), Story / StorySortie (beats, cues), the wing AI, the radio. The
hostile machines are one new SHARED system (HostileFlight, below), so any later mission (a coup, a defector, a duel) can use it.

## The fiction (1998, TAKANE, behind the line)
TAKANE is BETA country: the line is 20 km south and the basin's towns were evacuated and demolished. Nothing human should
be moving out there. Tonight the coast radar has a flight of TSFs crossing the basin low, **IFF dark, no flight plan, on
nobody's list**: no unit claims them. Command doesn't say who they might be. The pilots guess on the net: deserters, a
renegade unit, somebody's black-ops team, people who think the war is already lost. Whoever they are, they're taking
something out of the dead zone they shouldn't have.

Taka Flight goes up to intercept: identify, order them down, and if they won't land, stop them.

Lore rules kept: no G-bomb, no later history (no coup of 2001, no named real-world factions; terms swappable, IP policy).
The enemy never gets a name; the debrief's "UNIDENTIFIED" stays.

## Shape
| # | Phase | What happens |
|---|---|---|
| 0 | Briefing | Kuze: an unlisted flight crossing the basin, IFF dark. Identify, challenge, bring them down. "If they fire on you, you are cleared to return fire." No BETA expected along their route, but it's BETA country. |
| 1 | The run in | NOE north from the south hills to where radar last had them. |
| 2 | Contact | They're found doing their job (the MAIN roll). The lead challenges them on the open band: "Unidentified TSFs, this is Taka-1. Land and power down." No answer, or a short one. |
| 3 | The fight | TSF against TSF. They fight like pilots: cover, flanking, fly-bys, pulling back to regroup. |
| 4 | The break | When they're losing (half down, or the leader down) the rest run for the coast. The flight chases while CP allows, then CP calls it off. |
| 5 | RTB | Home over the south hills. |

## The hidden rolls (like LASERJAGD: no board grade, nothing shown)
- **MAIN, what they're doing:**
  - *convoy*: escorting trucks out of KAMIOKA's ruins toward the coast. Stop the trucks.
  - *cache*: on the ground at NISHIHARA, loading from a buried depot. Caught landed, they scramble.
  - *bait*: the radar track was a lure; they jump you from the high ground as you arrive.
- **STRENGTH:** 4, 6 or 8 machines by grade.
- **QUALITY:** their pilots by grade (ROOKIE never; PILOT / VETERAN / an ACE leader at A-S).
- **TWIST (in flight, never briefed):** none / *second element* (four more come out of the hills) / *the noise* (the
  shooting draws a BETA pack) / *the runner* (their leader breaks early and must be caught before the coast).

## What's new vs reused
| New (shared) | Reuses |
|---|---|
| HostileFlight: AI TSFs on the other side, with real damage both ways | SimBout's cat-and-mouse AI and its hit zones, the wing AI, Wingman models |
| The intercept sortie (gen_intercept.py) | SortieGen, SortieGrade, Story, TAKANE's role table |
| Its radio lines (written, unvoiced until approved) | Radio, briefing screen |
