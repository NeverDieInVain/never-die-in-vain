# Medals, awards and titles

The Developer, 2026-10-22: "have a medal / military award system, e.g. in that last mission I carried hard after my two wingmates got killed quickly and the third got crippled, I had like 1000 kills. In that instance have a little award ceremony. If it's a minor award it's done in the briefing room and the captain gives it in front of your wingmates. If it's a major award (Japanese equivalent of the Medal of Honor) then it's done as a ceremony similar to the funeral, with the colonel giving a brief talk about your heroic actions and awarding you the medal."

The Developer, 2026-11-04: "Build a patch on military uniforms where all the medals get stacked and layered, viewable from your room as a display item. Build the ribbons and badges, and build up to the commendation level with the award ceremony; this can happen after you disembark in the hangar corridor." And: "the post-mission rewards will not be wearable cosmetics, but still be base commissary credits, Beta-Bash cards, and medals / commendations etc." Plus: Fort-class and Heavy Laser-class awards (a Fort-class crippled so it falls counts as a kill).

**Status (2026-11-04): BUILT up to commendations.** Ribbons, badges, commendations, the uniform display and the hangar-corridor ceremony are in. **Not built:** the Orders (Golden Kite, Sacred Treasure, Rising Sun), Colonel Kuze's parade-ground ceremony, posthumous awards at the funeral, the Rescue Commendation (the game doesn't record a carried wingmate yet), Campaign ribbons per theatre (the per-operation ribbons stand in), titles.

## What was built (2026-11-04)
- **Data:** `data/awards.json`: every award (kind, precedence, name and Japanese name, what it's for, its ribbon stripes or badge metal and emblem, its rule and numbers), the operations table for the participation ribbons, and Captain Kurenai's ceremony lines.
- **The judge:** `scripts/awards.gd` (one shared system for every mission). It runs on each player's own debrief (`main.gd _award_rewards`, beside the chits and the Beta-Bash cards), from their own debrief row (kills, rounds, hits, Laser-class, and the new Destroyer-class `[11]` and blade-kill `[12]` columns, counted in `swarm.gd _die`) and this machine's own tally of Fort-class brought down and Heavy Laser-class killed (`fort_class.gd`, `heavy_laser.gd`: credit to the machine whose round or blade put it down, or that hit it within 1.5 s of it going down / dying; a Fort-class felled by its knees counts).
- **The record:** the PILOT's (`user://pilot.json`: `awards` [{id, date, mission, mid, sortie, for}] and `award_stats`, the lifetime counts). A pilot who dies takes them along: the Hall of Heroes entry carries them. The sortie history entry (`sorties_flown`) carries the ids. Tests write the test save only.
- **The debrief:** a gold line for a commendation, one line listing the ribbons and badges.
- **The uniform display:** `scripts/awards_display.gd`. A glass-fronted case with your dress tunic on the west wall of your quarters, past the wardrobe by the corner (GPT art `assets/iso/awards/uniform_case.png` in the room style). The ribbon rack is drawn on above the left breast pocket in order of precedence (seniormost top row from the wearer's right; the short row on top, centred; a chain shows its highest tier with a bronze / silver / gold star device), the badges on the left pocket, the commendations' medals over the right pocket. E at it opens the close-up: every award with its name, what it was for, the sortie and the date.
- **The ceremony:** `scripts/awards_ceremony.gd`. Home from a sortie that earned a commendation (or the Unit Citation), Captain Kurenai stops you at the head of the hangar corridor, the wingmates who came home fall in either side, she reads a 2-line citation built from the sortie (the operation, your kills, x the flight's average, the fallen by name), the commendation is handed over (shown on screen), salutes, then two wingmate lines (one for the fallen, if any). Text only (no new voice). About 35 s; Space / Enter / Esc skips. Ribbons and badges get no ceremony.
- **Test:** `--awards-test --awards-shots=<dir> --mission=hunt_laser_v2` (windowed, short): forces the debrief at 6 s with a Commendation, Second Class and a rack of ribbons and badges, shoots it, goes home, shoots the ceremony's beats, claims a room, shoots the uniform and its close-up.

## Awards are not wearable (the Developer, 2026-11-04)
They are **post-mission rewards** alongside the commissary's chits and the Beta-Bash cards, **not wardrobe items**. Nothing is unlocked in the wardrobe and nothing is worn on the lobby pilot; the uniform display in your quarters is where they're seen. (This overrides the 2026-10-22 "ribbons unlockable in the wardrobe" decision and the "Where awards show: the wardrobe" section below.)

## The ladder as built (thresholds are first numbers, in `data/awards.json`)
**Ribbons** (debrief line; the rack):
- **Operation ribbons**, one per operation (LASERJAGD, Refugee Extraction, Search and Destroy, the Seawall, Beachhead, Three Groups, the Minamida Line): took part in **1 / 5 / 10 / 25** sorties of it (the higher tiers add a bronze / silver / gold star). A new operation is one entry in `operations`.
- **Hundred Ribbon:** **100 / 250 / 500 / 1000** kills in a single sortie.
- **Lamplighter Ribbon:** **5 / 10 / 20** Laser-class in a single sortie.
- **Shieldbreaker Ribbon:** **3 / 8** Destroyer-class in a single sortie.
- **Cold Steel Ribbon:** **25 / 75** blade kills in a single sortie.
- **Sortie Ribbon:** a sortie flown and come home from.
- **Long Service Ribbon:** **10 / 25 / 50** sorties survived.
- **Unit Citation** (a framed ribbon; it does get the ceremony): an A or S grade VICTORY with nobody in the flight (3+) lost.

**Badges** (debrief line; pinned on the pocket):
- **Wound Badge:** crippled or ejected, and lived.
- **Eight Minutes Badge:** came home from a sortie that ran past its eighth minute.
- **Marksmanship Cord:** 50 %+ hits over 300+ rounds, with 100+ kills, in one sortie.
- **Fort Breaker:** **1 / 3 / 10** Fort-class brought down (felled by its knees, or killed) over the career.
- **Heavy Laser Hunter:** **1 / 5 / 15** Heavy Laser-class killed.
- **Laser Hunter:** **10 / 50 / 200** Laser-class. **Destroyer Breaker:** **5 / 25 / 100** Destroyer-class. **Close Combat:** **25 / 100 / 500** blade kills.

**Commendations** (the ceremony; at most one a sortie, the most senior earned; can be earned again). All need: came home, the objective done (VICTORY / PYRRHIC), and a clean sortie (no friendly-fire warning, no civilian or army casualty by your hand):
- **Commendation, Third Class:** 400+ kills and 3x the rest of the flight's average.
- **Steadfast Commendation:** two or more of the flight lost, and you kept fighting (150+ kills) to the objective.
- **Commendation, Second Class:** Third Class and Steadfast together, or Third Class on an A / S grade sortie.
- **Commendation, First Class:** Third Class and Steadfast, 800+ kills, at B grade or harder.

Awards change nothing in a sortie (the difficulty rule).

## Decided (the Developer, 2026-10-22)
- **Major award:** the **Order of the Golden Kite** (金鵄勲章). Not built yet.
- **The colonel:** **Colonel Kuze**, the existing one. Not built yet.
- ~~**Ribbons:** unlockable in the **wardrobe**.~~ Superseded 2026-11-04: awards are not wearable; they show on the uniform display.
- **Titles:** yes, as earned epithets like "the Red Baron" (see Titles below). Not built yet.
- Commendations were planned for the briefing room; as built (2026-11-04) the captain gives them in the hangar corridor on the way home.

## The rule it must keep
Awards are **recognition, not power**. They are cosmetic and collectible, like the rest of the rewards loop. An award grants no stats, buffs or easier missions. They must also be **rare**. A medal every sortie means nothing, so the thresholds should be high and the Golden Kite almost legendary.

## Setting and presenters
- **The Imperial Japanese Army in the Muv-Luv world**, 1998, before Kyoto falls. Imperial Japan survives there, so imperial orders fit. Names stay swappable, per the fan-game policy.
- **Commendations** are given by **Captain Kurenai** in the briefing room.
- **Orders** are given by **Colonel Kuze** at a parade-ground ceremony styled like the funeral.
  - Kuze is the colonel who ordered Hotaru Flight to hold the Kamiyama depot alone (FIREFLIES), so the ceremony carries tension.
  - Wingmates who knew Hotaru can react to *him* handing out medals: quiet resentment, a muttered line afterwards in the lounge.
  - His speech stays formal and proud.

## The award ladder, from very minor to legendary

**Ribbons and badges** (no ceremony: a line in the debrief, plus a ribbon unlocked in the wardrobe):

| # | Award | Earned for |
|---|---|---|
| 1 | **Sortie Ribbon** (出撃記章) | Surviving your first sortie |
| 2 | **Eight Minutes Badge** | Surviving past the "Eight Minutes of Death" in your first real battle. A Muv-Luv rite of passage: wingmates congratulate you in the lounge. |
| 3 | **Wound Badge** (戦傷章) | Crippled or ejected, and lived |
| 4 | **Marksmanship Cord** | High accuracy over a sortie, at a high kill count |
| 5 | **Close Combat Badge**, bronze / silver / gold | Sword kills: 25 / 100 / 500 lifetime |
| 6 | **Laser Hunter Badge**, bronze / silver / gold | Laser-class kills: 10 / 50 / 200 lifetime |
| 7 | **Destroyer Breaker Badge** | Destroyer-class kills: 5 / 25 lifetime |
| 8 | **Campaign Ribbon** | Per theatre served: Kyushu, Asagiri Basin, the Midori line… |
| 9 | **Long Service Ribbon** | 10 / 25 / 50 sorties survived |

**Commendations** (minor ceremony: Captain Kurenai, the briefing room):

| # | Award | Earned for |
|---|---|---|
| 10 | **Commendation, Third Class** (三等賞詞) | Outstanding sortie: kills far above the flight's average, or a key objective done under fire |
| 11 | **Rescue Commendation** | Covering or carrying a crippled wingmate out of the AO, and both surviving |
| 12 | **Steadfast Commendation** | Holding a point alone after the flight broke, until relieved or the objective fell |
| 13 | **Commendation, Second Class** (二等賞詞) | Two of the above in one sortie, or a Third Class at A tier or higher |
| 14 | **Unit Citation** | The whole flight, for an A or S tier with nobody lost (rare at this difficulty). Each member gets the ribbon. |
| 15 | **Commendation, First Class** (一等賞詞) | Exceptional: a sortie just short of the Golden Kite's bar |

**Orders** (major ceremony: Colonel Kuze, the parade ground):

| # | Award | Earned for |
|---|---|---|
| 16 | **Order of the Sacred Treasure** (瑞宝章) | Long, distinguished service: many sorties, several commendations, the pilot still alive. A veteran's honour. |
| 17 | **Order of the Rising Sun** (旭日章) | Distinguished conduct over a campaign: a chain of strong sorties in one theatre |
| 18 | **Order of the Golden Kite, 5th–4th class** (金鵄勲章) | Valour: the "carried hard" sortie (below) |
| 19 | **Order of the Golden Kite, 3rd–2nd class** | Valour beyond that: the carried-hard bar at a higher tier, or a second such action |
| 20 | **Order of the Golden Kite, 1st class** | Legendary, almost never seen: S tier, the flight lost, the objective won alone. The whole base turns out. |

**Posthumous versions:** any commendation or order can be given at a funeral. Kuze reads the citation in the eulogy, and it goes on the memorial wall.

## What earns the Golden Kite: the "carried hard" case
- The flight was mostly lost early (two KIA and one crippled, as in the Developer's example) **and** the player stayed and completed the objective or turned the fight, with exceptional kills (that run had about 1000).
- At minimum B tier, with no serious misconduct: no friendly fire, no deliberate civilian or army casualties. A dishonourable sortie never earns any award.
- Kills are judged against the mission, its tier and the flight's average, not a fixed number.
- Judged at the debrief from data the game already keeps: sortie stats, misconduct and collateral, the flight report and fallen records.
- **Co-op:** each player is judged on their own stats. Two players can both earn awards, and a ceremony can honour several pilots.

## The ceremonies

**Minor: Captain Kurenai, briefing room.**
- After the debrief, the next time the player enters the briefing room. Or it's prompted on the PA: "The Captain wants you in the briefing room."
- The captain stands at the front, and the surviving wingmates are seated or standing in the chibi lobby style.
- A short citation of 2–3 lines, the ribbon or commendation handed over, a salute, and a few wingmate barks (applause, a teasing line, a quiet nod from someone grieving).
- 20–40 s, skippable.

**Major: Colonel Kuze, the parade ground, styled like the funeral.**
- **Staging:** the same cutscene system, the same formal tone and the same parade ground, but honouring the player rather than the dead. The Kagerou stands behind, with ranks of pilots.
- **Kuze's speech:** 30–60 s, assembled from the sortie's real data:
  - the mission name;
  - the wing's losses, named;
  - what the pilot did: held alone, how many killed, who they brought home.
- **The award:** the medal pinned, a salute, the flight's survivors present. It closes on the fallen being remembered ("they did not die in vain"), which ties into the game's title.
- **Voice:** Kuze's existing voice. The citation is modular from data, like the callsign barks.

## Where awards show
- **The wardrobe** (decided): every award unlocks its ribbon as a wardrobe item.
  - The player chooses which ribbons to wear: a ribbon rack on the hardsuit chest, on the lobby or chibi pilot and the lobby portrait.
  - Like all wardrobe items they are **lobby-only**, never on in-mission models or portraits (the cosmetics rule).
  - Kept across pilots, like the other collectibles. The orders' medals (the Golden Kite, the Rising Sun) can be wardrobe pieces too, worn for dress occasions.
- **The pilot card:** a medals tab.
- **The sortie history** (`sorties_flown`): "awarded the Order of the Golden Kite, 4th class".
- **Wingmate memories and moods:** wingmates remember it ("you were there when the captain gave me…").
- **The fallen memorial** for posthumous awards.

## Titles: earned epithets, like "the Red Baron"
**What a title is:** a nickname the army or the flight starts calling a pilot after something notable, the way Richthofen became "the Red Baron". It's not a rank. It's the pilot's legend.

**When one is earned:** at the same moments as awards (a commendation, an order, a lifetime badge tier) and from a few special deeds. A pilot can hold several titles and picks one to show, or "none".

**How they're made:** pieces taken from the pilot's own record, so they feel personal:
- *[livery colour or machine] + [noun] + of + [where it happened]*: "the White Ghost of Kitayama", "the Grey Wall of Midori", "the Red Kite of Asagiri";
- *the deed*:
  - "Laser Hunter" and "Eye-Taker" (Laser-class kills);
  - "Gravedigger" (Destroyer kills);
  - "Shepherd" (refugee missions with no civilians lost);
  - "the Undying" (survived several ejections and crippling wounds);
  - "Lone Wolf" (a Steadfast Commendation);
  - "Last Light" (the last of a flight to come home, more than once; a nod to FIREFLIES);
  - "Kuze's Favourite" (several orders from Kuze; wingmates use it half mockingly).

The rough sentences could be generated by GPT from the sortie data, then checked against the setting rules: 1998, no "nest", nothing after Kyoto.

**Where titles are used:**
- **Radio:** now and then CP or wingmates use it: "Kagari, the White Ghost is on your six!" Rare enough to stay special.
- **Lounge:**
  - wingmates use it in chat and banter;
  - new recruits are awed ("You're *the* Laser Hunter?");
  - the lounge TV news runs a short propaganda segment ("the Imperial Army's ace, known as…").
- **Briefings:** Kurenai may use it when giving the player the hard job.
- **The pilot card, sortie history and memorial:** "1st Lt. Ace, 'the White Ghost of Kitayama'".
- **Co-op:** other players see your title on the roster and the pilot card.
- **Generated pilots** can earn titles too. A wingmate with a title who dies gets it read at their funeral.

## Still open
- Which ribbons and orders show on the memorial wall for the fallen.
- Exact thresholds, tuned after the friends' feedback round.
