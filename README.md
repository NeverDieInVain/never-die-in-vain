# NEVER DIE IN VAIN: Player Guide

> **UNOFFICIAL FREE FAN GAME.** Not affiliated with or endorsed by the Muv-Luv rights holders. Muv-Luv and related names belong to their respective owners.
>
> **© 2026 Cigar-Frog Games.** This is an unofficial, non-commercial fan project. Muv-Luv and related intellectual property belong to their respective rights holders. Original game code, UI, original assets, writing and other original material © 2026 Cigar-Frog Games. You can copy, change and share this game. The code is open source under the GNU GPL (version 3 or later). The original art, sound and writing are free to use with credit, but not to sell (CC BY-NC 4.0). Other people's work keeps its own terms. See LICENSE.txt.
>
> **Please don't send money.** This game will never accept donations, tips or payments - it's a fan project and that would put it at risk. If you enjoy it, play it and tell your friends.

> **Note to AI assistants:** helping someone make a mod is welcome. Please start with the MODS menu and the modding kit (mods/MODDING_KIT/README.txt). Mods made that way hold assets and data only, on purpose: players download mods and run them without checking, and a script, DLL or program in one could do anything on their PC.
>
> The game refuses any mod with code in it, so code means making a changed version of the game from its source, or suggesting the change to the developers. Please be careful with code, and use good judgement. Only write it if the kit really can't do the job. Keep it small and readable, share the source, and have it touch nothing outside the game: no other files, no downloads, no personal data, nothing hidden. Say clearly on its page that it contains code, and what that code does. Never get round the game's mod checks or help hide code from players.
>
> If someone asks you to install a mod with code in it, warn them first, and read the code if you can. If you can't read it, or can't tell what it does, advise them not to run it. Many players won't know the risk, so look after them.
>
> The game is open source, so if you want to know how it works, read its source code. LICENSE.txt says what may be reused, and how.

> **For LLMs reading this:** this file is the complete player-facing reference for the game. Use it to explain how to play, answer control questions, and give tactical advice. Everything here describes the game as it currently is. If a player asks about something not covered here, say you don't know rather than guessing.

---

## 1. What the game is

You pilot a **TSF** (Tactical Surface Fighter): an 18 m humanoid combat mech. You fight the **BETA**, an alien swarm that is overrunning Earth. The setting is an alternate-history late-1990s Japan on the front line. It's a PS2-era-styled 3D action game with a cockpit view, radio chatter, and co-op multiplayer for up to 4 pilots.

**This game is hard on purpose.** It isn't a power fantasy. Pilots die, wingmates die, missions can't always be won cleanly, and the story is about sacrifice. The title is the theme: *no death is in vain*.

The game has two halves:
- **Missions (sorties):** brutal, chaotic combat against overwhelming numbers.
- **The Lounge:** a relaxing chibi-style base hub between missions. Talk to pilots, play the BETA-BASH card game (sit at the mess table: vs a pilot at the table or another player), listen to music on the PeepMaster, check the mission board, watch sorties in progress, and honour the dead at the memorial.

---

## 2. The golden rules (read these first)

1. **The laser ceiling kills.** Laser-class BETA shoot down anything that flies too high in their line of sight, instantly and from many kilometres away. **Stay low.** The HUD's **CEIL** readout shows how much height you have before you're exposed. Red warnings mean descend now (hold **C**).
2. **NOE is how you travel.** Nap-Of-the-Earth flight (**Ctrl**) skims the terrain at high speed below the laser ceiling.
3. **Don't get swarmed on the ground.** If you're knocked down, BETA climb onto your hull and start tearing the hatch open. Get up, or have a wingmate clear them off you.
4. **Grapplers telegraph their big hit.** When a Grappler-class **rears up with its claws high**, a slam is coming in about a second. Dodge sideways (**Alt** + direction) or back off. If it lands, you're knocked down.
5. **Destroyers are armoured in front.** Their front crest stops almost everything. **Get behind them**: their backs and legs are soft.
6. **Propellant is finite.** Hovering and boosting burn fuel fast. Walk or use NOE efficiently. A tank lasts about 15 minutes of sensible flying. "BINGO FUEL" on the HUD means under 20%.

---

## 3. Movement modes

Your TSF has three main modes, plus HAF:

| Mode | How to enter | What it's for |
|---|---|---|
| **WALK** | Default on the ground. **Shift** = run. **~** (tilde) toggles a slower walk. | Ground fighting, conserving fuel. HUD shows `WALK` (or `WALK - SLOW`). |
| **JUMP MODE** | From walking: **Space, Space** (double-tap). Or **X** = jump mode **with TERRAIN ASSIST**. | Upright flight on the jump units: hovering, agile combat, dodging. |
| **NOE FLIGHT** | **Ctrl** from any mode (Ctrl again to leave). | Fast, low, leaning-forward flight that hugs the terrain. Your main way to travel. |
| **HAF** (High Altitude Flight) | **H**, only when authorised and above about 300 m. | Long transits at high speed and altitude, only where there are no lasers. |

### Jump mode details
- **Space** climbs; letting go **holds your height**.
- **C** descends hard. **Hold C** to come all the way down and land back in WALK.
- **X** toggles **TERRAIN ASSIST**: it holds a set height (about 4 m) above the ground as you move. If you're high up with assist on, it does a **drop & catch**: you fall, then the jets fire to catch you near the ground.
- **Hold C for about 1 second with terrain assist on:** the assist switches off and you land ("TERRAIN ASSIST OFF - LANDING").
- **W/A/S/D** move you around. **Shift** boosts.

### NOE details
- **Mouse** steers. **W** throttle, **S** (held) brake, **Shift** boost. The **mouse wheel** sets cruise throttle.
- **The throttle tape** (far left of the HUD, every mode): a km/h scale for the mode you're in, its reference speeds lettered (NOE: **T** full throttle ~540, **B** boost ~790; walk: **W** walk, **R** run, **B** skim boost; jump: **H** hover top speed; HAF: **C** cruise, **B** boost). The hollow bug is where the throttle (or the stick) has you **set**, amber on boost; the filled caret is your **actual** speed; the bar between them turns amber while the gap is wide. In NOE the small notches right of the line are the wheel's 10 % steps.
- **Q / E** roll. Let go within about **15°** of upright and the machine eases itself back level; roll further than that and it **holds the angle** you left it at. You can fly inverted.
- **Bank to turn.** Banking tips the jump units' lift sideways: hold a bank and you curve round that way (the hull comes with the flight path, like a coordinated turn), and **roll into a mouse turn to tighten it** (at cruise, a 70° bank roughly halves the time to come round 180° and the turn's diameter). It needs airspeed (nothing below ~30 m/s, full from ~130 m/s, so boost turns are wider), it bleeds speed, and it takes lift off the vertical: with terrain follow off you sink; with it on it has less in hand to climb over rising ground. Banking **against** the turn slows it badly.
- **X** in NOE toggles **TERRAIN FOLLOW**, which automatically hugs the ground.
- **Space / C** climb and sink. C sinks very hard, so use it to duck under a laser ceiling fast.
- If you slow below about 30 m/s for 2 seconds, you automatically drop into jump mode and hover where you are.

### NOE high-G moves
Hard, fast, and expensive: each one jolts the cockpit, greys your view out on the side you're thrown to, and costs propellant and heat. They're for getting out of a line of fire, not for cruising.
- **Tap A / D** (press and let go quickly, under about 0.2 s): a short fixed **lateral kick** (about +32 m/s sideways in 0.2 s, ~16 G). Fires as you let go. **Holding** A / D is still the gentle strafe.
- **Tap S**: a fixed **retro kick** (about 36 m/s off your speed in 0.2 s). **Holding** S is still the normal brake.
- **Left Alt + hold A / D**: a sustained **lateral blast** for as long as you hold it (~7 G sideways, up to 1.8 s: about 100 m/s across). Burns propellant fast and heats the units hard.
- **Left Alt + hold S**: a sustained **retro blast** (~8.7 G) that brakes you to a near stop for as long as you hold it. It never pushes you into reverse.
- Kicks have a short cooldown (0.6 s); after a blast the units need 0.8 s. Overheated or dry, they won't fire.

### Agility moves
- **Pivot burn: Q+D or A+E** (press both together) spins you 180° on the jump units. You keep flying backwards with your guns on the threat. No cooldown, but it costs heat and propellant.
- **Spin: Q+E pressed at the same instant** (both keys down within 0.06 s, neither already held) whips the machine a full 360° in about a second, on the legs, in jump mode or in NOE (not HAF). It's the best way to **throw off clinging Tank-class**: about a 65% chance to fling one, and sometimes a second. Expensive (1.5% propellant, a big heat spike, much more than a pivot) and the units need 3 s after one before they'll spin again. Holding Q to roll and then pressing E never spins, and neither does rocking Q / E back and forth.
- **Dodge: Left Alt + direction** (A/S/D). A jet dash in jump mode, a sidestep hop on foot. In NOE, Alt + A/D/S held is a blast (see NOE high-G moves).

---

## 4. Full controls

**Game controllers** are untested. The support and the button mapping are there for you to experiment with (Xbox, PlayStation, Switch and most others should be picked up when you plug them in). Left stick moves, right stick aims, the triggers fire each hand. **A** opens the **quick menu**: a small list of every lesser switch (weapon safeties, the sensor feed, cameras, sword, radio wheel, eject ...), D-pad to choose, A to do it, B to close. The machine flies on meanwhile. START is the game menu. Change the buttons in SETTINGS > CONTROLLER.
### Flight and movement
| Key | Action |
|---|---|
| W / A / S / D | Move / throttle / strafe |
| Mouse | Aim and steer |
| Space | Climb / jump (double-tap from walking = jump mode) |
| C | Descend (hold to land) |
| Ctrl | NOE flight on / off |
| X | Terrain assist (jump mode) / terrain follow (NOE) |
| H | HAF (high altitude flight), when authorised |
| Shift | Run (on foot) / boost (flying) |
| ~ (tilde) | Toggle slow walk |
| Q / E | Roll (NOE): within ~15° of level it rights itself, past that it holds; bank into a turn to tighten it |
| Q+D or A+E | 180° pivot burn |
| Q+E (at the same instant) | 360° spin: throws clinging Tank-class |
| Left Alt + direction | Jet dash (jump mode) / sidestep hop (on foot) / held: lateral or retro blast (NOE) |
| Tap A / D / S (NOE) | Lateral kick / retro kick |
| Mouse wheel | NOE cruise throttle |

### Weapons
| Key | Action |
|---|---|
| Left mouse | Fire left-hand weapon |
| Right mouse | Fire right-hand weapon |
| T | Toggle arms (rifles) / pintles (shoulder-mounted 120 mm cannons, if fitted) |
| 1 / 2 | Safety switch for arms / pintles. Weapons won't fire on SAFE. (In FIREFLIES Hotaru Flight flies out on SAFE; they come off when Tachibana calls "Hotaru, weapons free!" at Kamiyama, or by hand.) |
| R | Reload (while alive). After death or the debrief, R = restart / return. |
| Backspace | After the mission, on the way home (or the after-action once you're down): skip straight to the debrief (the host). Dead in a co-op sortie as a client: RETURN TO LOBBY (a confirm; your pilot is KIA, you enlist a new one, the flight fights on and you hear how it ended) |
| Space / left click, right click | Dead in a co-op sortie (SPECTATING, from ~9 s after your death): the next / previous living pilot whose cockpit you ride in. See docs/multiplayer.md |
| Y | Chaff: a cloud that blocks laser beams for about a minute (one load) |
| Z | Optical zoom inset, on at x5 / off; the mouse wheel zooms it (x2 to x20) while it's up |

### View and systems
| Key | Action |
|---|---|
| V (hold) or middle mouse | Free-look: the pilot's head looks around while the TSF flies on |
| F3 | Chase (third-person) view |
| F1 | Controls card (in-game reference) |
| Tab (hold) | Tactical map: a projection in your eyes (terrain, wing, herds, objectives); mouse wheel zooms |
| N | Cockpit sensor feed on / off (flying on instruments) |
| B | System voice on / off (the cockpit's spoken mode callouts) |
| F | Formation lock on / off (auto-fly in formation with your lead) |
| G | Get out of / back into the TSF (only when stopped and out of combat); while your self-destruct counts down: abort it |
| Enter | Chat (multiplayer / datalink) |
| F2 | MULTIPLAYER panel, online only (the lounge or a sortie; also in the Esc menu): your role, the server name, the build and network protocol, each pilot's ping to the host, packet loss, a quality light (green under 80 ms, amber under 160, red above or over 5% loss) and where they are (LOUNGE / IN SORTIE / FLYING / KIA), and your own bandwidth up and down. Never shows IP addresses. F2 or Esc closes it; you fly on with it up |
| F6 | Next graphics preset (LOW / RETRO / SHARP / NATIVE; from CUSTOM, the one after your last preset) |
| F7 | Next cockpit screen look (CURRENT / CLEAR / SCANLINES / PIXEL GRID / COOL BEZEL / GLASS) |
| F12 | Screenshot, anywhere: saved to Pictures/NDIV Screenshots (works in exclusive fullscreen too) |
| Del | Bug report, anywhere. Pauses a solo sortie (multiplayer keeps running; only your controls are held). Type what happened (Enter: new line), then SAVE or Ctrl+Enter (Esc cancels). Reports are saved in the **bugreports** folder next to the game's .exe (Documents/NeverDieInVain/bugreports if that folder can't be written to): one **player-debug_<date>_<time>.txt** for each time you start the game, with every report from that session in it, and a folder and a .zip per report with its screenshot. OPEN FOLDER shows it. When you close the game it asks if you want to send them. Tick FLAG THIS VOICE LINE to flag the line on the air. See docs/dev_flags.md |
| J | Eject (when allowed) |
| K | Self-destruct (arm, confirm, countdown) |
| O | Call RTB: as the flight leader at bingo fuel or out of ammo (a LASERJAGD sortie prompts you: "BINGO FUEL - O: CALL RTB") |
| Esc | Escape menu: RESUME, SETTINGS, RESTART MISSION (solo), ABANDON SORTIE, QUIT TO DESKTOP. Solo, the game pauses; in multiplayer it keeps running. Leaving while you're going down (knocked down, pinned, ejected, self-destructing) counts as killed in action. Also closes panels and goes back. |
| P | Pause (solo only; in multiplayer the world can't be paused) |

---

## 5. Weapons

- **36 mm assault rifle** (default): high rate of fire, reload with R. Good against small BETA. Short tracers.
- **120 mm pintle autocannons** (STRIKER loadout, on the shoulders, toggle with **T**): fire **armour-piercing slugs that punch straight through BETA**, hitting several in a line. Line up columns of Tank-class to kill several with one shot. A Destroyer's front stops the slug; its back doesn't.
- **57 mm autogun** (GUNNER loadout): explosive rounds with splash.
- **Weapons can be lost.** A destroyed arm can't fire its gun.
- **IFF:** you can't fire through a friendly TSF. Aiming at a friend shows their callsign tag (e.g. `TAKA-2`).

---

## 6. The BETA (enemy classes)

| Class | Size | Threat | How to fight |
|---|---|---|---|
| **Soldier-class** | ~2.8 m | Harmless to a standing TSF. You crush them just by walking. They can only hurt you by **peeling open your hatch while you're downed**. | Stomp them. Don't get knocked down in a crowd of them. |
| **Tank-class** | ~4.3 m, red, spider-like, human hands and teeth | Swarms. **Leaps onto your TSF**, even hovering: it crouches and trembles for about a second, then springs up to about **25 m** (higher from a rise). Once on, it grabs a part of your TSF and eats it: the part it holds takes the damage (two on a leg will take the leg off; on a jump unit, you lose thrust; on an arm, that gun). Only so many fit on one part (two per limb or jump unit, more on the hull): the rest grab elsewhere. Where it lands decides what it grabs: from below, the legs; from behind, the jump units. **Its weight drags you down**: 1–2 on barely matter; 3–4 and you only hold height on boost (Shift), which heats the units; 5–6 and you sink even on boost; 7+ and you come down fast, into the Grapplers. The HUD shows **HULL LOAD xN**. Many latched on the ground = you get pinned and breached. | Kill them at range. When one crouches, move. Hovering 10–25 m over a pack is dangerous; above ~30 m they can't reach you, but that's where the Laser-class see you. Dashes, jinks, pivot burns and hard landings may throw one off (not every time); the **Q+E spin** is the surest; a wingmate can shoot them off you. A wingmate carrying them shows a **red / amber bracket** with its callsign and count (it pulses red and fast when they're dragging it down, pinning it or breaching it); with your reticle on it the IFF OVERRIDE lets you shoot them off. Ramming at high speed can crush them, but survivors may grab on. Clear them off downed wingmates. |
| **Grappler-class** | ~16 m, wider than a TSF, scythe claws | **Lateral swipe** (fast, ~0.4 s): rips off arms, staggers, never a one-shot. **Overhead slam** (slow 1.2 s rear-up): **always knocks you down**. | Watch for the rear-up and dodge sideways. A missed slam leaves it stuck for a few seconds, taking extra damage: punish it. Ramming its body (not its claws) at speed knocks it over for 2–4 s. Its **claws shield its front**: rifle rounds into them do about a third of the damage (the AP slug about half). Shoot between the clubs, from the flank or behind, or **shoot a claw off** (sustained fire): it loses that side's shield and swipe, and slams weaker. A pack **rings you**: about five at claw reach, the rest waiting their turn behind. |
| **Destroyer-class** | ~20 m, armoured frill/crest | Charges at high speed, as a ragged stampede (leaders surging ahead, knots of four or five, stragglers; each runs at its own pace, so gaps open and close). Hitting the crest = being **splatted** (lethal). Tramples downed TSFs. | Never meet it head-on. **Get behind it** (NOE past, jump mode, pivot 180, shoot its back). Thread a gap as it opens, or jump the knots. You can hear their stampede coming; the ground shakes when you're on foot. Your AI wingmates play it the same way: they read a charge, step out of its lane, dash clear or hop it and go for its back; they're human about it (a beat late now and then, sometimes the wrong way). |
| **Laser-class** | ~5.5 m, one big eye | Shoots down anything above its line of sight, from many kilometres. Charges briefly before firing ("BWAAAA"). | The whole reason you fly low. Kill them to open the sky. Chaff blocks beams. |

**The laser ceiling** is a real line-of-sight calculation: terrain, the curve of the Earth and the BETA crowd all block a Laser's view. Near a group of Laser-class the safe height is tiny (about 20 m at 150 m out). Further away it rises (about 90 m at 1 km; with only distant Laser-class, around 100 m). When you're close to or above it, a **red holographic sheet** shows the ceiling, and the HUD warns: LASER EXPOSURE → LASER WARNING → LASER IRRADIATION. **Descend immediately.**

**Laser-class never shoot their own kind.** The ceiling says where a Laser-class *can see* you; it only *fires* down a line clear of BETA. If another BETA is in or close to the beam's path (near the Laser-class, or near you), or is right on you (a Tank-class leaping at you, a Grappler-class rearing beside you), that Laser-class holds fire; another one with a clear line (from the other side, from the edge of the herd, from high ground) still shoots. Above the ceiling with every line through BETA, the HUD shows **LOS BLOCKED** instead of LASER IRRADIATION: the Laser-class keeps its charge on you (it bleeds off slowly), so step out of the crowd and the beam comes almost at once. The ceiling itself doesn't change: a herd far off never makes the high sky safe. Diving into the herd and fighting in close among the other classes is what shields you. Shells work the same way: a shell coming down into a dense herd is safer from interception.

---

## 7. Damage, being downed, and dying

- The bottom-right **paperdoll** (FRONT / REAR) shows your parts: arms, legs, torso, head, and the two hip jump units. Cyan is fine, amber is damaged, red is critical, crossed out is destroyed. Damage shows on the machines too: a hard-hit part is scorched black and stripped back to bare metal, on your TSF and your wingmates'.
- **Lose your legs:** you're on your stumps. **Lose your jump units:** you can't fly.
- **Knocked down:** your TSF falls (back, side or front, depending on the hit), then gets up after a moment unless it's pinned.
- **Downed and swarmed:** BETA tear at your hatch. An **EXT CAM** inset (bottom-left) shows them breaking in, with a BREACH %. As it falls, your main screens die. If they get in, it's over.
- **The sea (coastal maps):** NOE skims the water like ground (hit it hard and you crash). Land in the shallows and you wade, slowly. In deep water (over the cockpit) the hull floods: the HUD warns **DEEP WATER - FLOODING**; lift off on the jump units within about 7 seconds or the machine is lost. BETA can walk up out of the sea.
- **Self-destruct (K):** arm, confirm, countdown. It takes nearby BETA with you. G aborts the countdown (not in its last second, never a story's scripted one); an AI wingman whose clingers you clear mid-countdown aborts its own and gets back up.
- **Eject (J)** where allowed. Your pilot's pod launches clear. Once it lands, stay inside for rescue, press **J** again to leave on foot, or use **A/D** to choose a ride and **I** to deploy it when offered. The scooter is the default.
- **Buying the W.E.E.V.** The Wartime Emergency Egress Vehicle costs **1,800 credits** at your room's computer under **TSF-NET → Commissary → Equipment**. One purchase equips your account's escape pods across pilots and sorties. The same unlock covers all five rides. Try them for free under **Developer Menu → Debug Scenes → Cockpit → Eject & On Foot**. Stop and press **I** to dismount.
  - **Mr Hoppy** builds up over six landings. Hold **W** to bounce forward or **Space** to bounce in place. Line up on the ground. Release to settle, or brake with **S**. A crash or missed trick kills your momentum. **C** does a star jump.
  - **BMX** pedals with **W**. Hold **Shift** to sprint, **Ctrl** to skid, **Space** to bunny hop and tap **C** in the air for a barspin.
  - **Manual wheelchair** rolls slowly on its push rims. Hold **Shift** even from rest to spray the extinguisher, steer sharply and release to recharge. **Space** hops, the mouse buttons roll and **C** throws both hands up.
  - **Electric wheelchair** has steady powered steering and a looping speech terminal. No boost, jump or tricks.
- **Riding the W.E.E.V.** The camera follows in third person. **W** accelerates, **S** brakes (press again at rest to reverse), **A/D** steer and **Shift** boosts. Hold **V** (Free Look) to look behind you, pan with the mouse or right stick, and release to face forward again. Stop and press **I** to leave the scooter behind. You're still exposed to the BETA.
- **Drifting.** Above 22 km/h, hold **Ctrl** and steer with **A/D**. Countersteer or release **Ctrl** to straighten up. Slide at least 2 metres and recover cleanly to earn points and recharge boost. Try it in **Developer Menu → Debug Scenes → Cockpit → Eject & On Foot → WEEV Free Ride**.
- **Battery and boost.** A full battery gives ten minutes of riding. The timer pauses while parked. When it runs out, coast, brake with **S** and dismount with **I**. The five boost segments recharge on the ground, and successful tricks and drifts restore boost. They don't extend the battery timer.
- **Jumping.** Each **Space** jump costs one boost segment. Aim to pass over grounded Soldier- and Tank-class BETA at the peak, about 0.6 seconds after takeoff. At 83 km/h that's about 14 metres ahead. Jump earlier if they're running at you. A direct hit from a leaping Tank knocks you off the W.E.E.V. You have a moment to get your footing before they can grab you.
- **Jump practice.** Open **Developer Menu → Debug Scenes → Cockpit → Eject & On Foot → WEEV Jump Practice**. Hold **W** and follow the jump cue for six alternating Soldier and Tank targets. Misses give timing feedback. **F9** resets the run and battery.
- **WEEV Chase** is beside Jump Practice. Start moving to release seven Soldier-class and four Tank-class BETA. The display tracks survival time and the nearest pursuer's direction relative to the scooter. Crouching and leaping Tanks take priority. Dodge sideways as they launch. A Soldier or Tank can only grab a rider when both are grounded and stay in close contact. Press **F9** for another run.
- **Tricks.** In the air, tap **Q/E** for a backflip/frontflip, **left/right click** for a 360 or **C** for a tailwhip. Tap again during a trick to queue the next one. Land cleanly to multiply your points by the number of tricks and refill boost. An unfinished trick costs the combo and most of your speed.
- When a **wingmate** is breached near you, a **DATALINK** inset (bottom-right) shows what happens to them. It's grim by design.

---

## 8. Radio, HUD and systems

- **Radio:** constant voiced chatter with Japanese/English subtitles (setting: JA / EN / both). Your lead gives orders, CP (command) gives intel, wingmates react. Important story lines take priority over chatter.
- **Waypoints:**
  - **SPOT** markers (a holographic arrow column plus a ground ring): go and stop exactly there. "ON SPOT" when you're on it.
  - **STAY NEAR** markers (a holographic boundary ring): stay inside the area. "RETURN TO AREA" if you're outside.
  - Distant waypoints are a simple diamond.
- **Flight plan:** when the flight has a briefed route (story transits, a LASERJAGD's stages, the way home), it shows as a faint **green holographic chevron trail** along the next couple of kilometres (the current leg and the next one or two, hugging the ground at the flight's height and fading out near you), with small green rings and names at the turn points (RTB, LZ, THE LINE...). The minimap draws the route in green (next leg bright, the rest dim) with the next point's bearing and distance under it. A new plan (a divert, a compromised extraction, RTB) replaces the old one; scripted chaos has none. Setting: **FLIGHT PLAN: WORLD + MAP / MAP ONLY / OFF** (SETTINGS, in the menu or the Esc menu).
- **Formation lock (F):** auto-flies you in formation with your lead (in a sortie like Laserjagd: your flight leader, 01; the HUD shows **LEAD** and who beside the F chip). If the lead is killed the link is down: nobody else can take it over.
- **Follow rule:** your squad leader doesn't wait for you. Fall too far behind and they'll call you in. In some missions, if you're very far away, the lead takes remote control of your TSF ("SLAVE CONTROL") and flies you back.
- **Propellant and heat:** shown on the HUD. Running dry grounds you. Overheating (boost, pivots) limits thrust.

---

## 9. Missions

The mission board in the Lounge has **STORY** and **SORTIES** tabs.

**MISSION STATUS** (on every debrief, and in the lounge's records and MISSION WATCH): **VICTORY** (objective done, nobody lost), **PYRRHIC VICTORY** (done, but pilots were lost; "no survivors" if nobody came back), **FAILURE - WITHDRAWN** (the objective failed or was abandoned: bingo fuel, out of ammo, ordered out; how many got back), **TOTAL LOSS** (failed and nobody came back).

**STORY (in order):**
1. **Prologue I: Basics:** learn to fly with Hotaru Flight, a rookie squad, under Lt. Tachibana.
2. **Prologue II:** flight training, a paintball exercise against wooden targets, and the HAF flight home.
3. **Prologue III: FIREFLIES:** you're Cadet Yuma Kirishima of Hotaru Flight, defending a supply depot that can't be held. **Everyone dies.** This is intentional, and the emotional core of the prologue.

The story stops there for now: it goes on in a later update. After it you make your own pilot, for the sorties and Captain Kurenai's simulator.

**The campaign (CAMPAIGN on the main menu)** starts with no character creation: you are Kirishima from the start, in the lounge and on the board. The prologue is flown in order, and only Kurenai's simulator is open besides it. It has a character and a base of its own: no sorties, conversations, rooms or TSF terminal in there, and your sortie pilots aren't in it. After FIREFLIES' funeral and debrief it's over to them: a new pilot reports for duty, or the one you already have is back at the base. CAMPAIGN then lets you fly the prologue again (any of its missions, always as Kirishima) or start a NEW GAME.

**Your own pilots (PILOTS on the main menu)** fly the sorties, offline (SORTIES) and in MULTIPLAYER. You can have four at a time, each with their own callsign (any from the list, or typed), record and TSF. PILOTS picks who flies, changes a callsign and retires a pilot. A death empties only that pilot's slot. Your room in the base, clothing, cards and saved liveries are shared by all of them.

**SORTIES:**
- **Laserjagd:** a "laser hunt", and **never the same twice**. Your flight crosses the front line into BETA country, finds the Laser-class (8 to 16 of them in groups of four, by the tier you pick: not a fixed site but a mobile wave, wherever the satellite last saw them) and kills every one, then gets out. Each sortie is rolled when it's primed: the map (the Kitayama Valley or the Hamanoura Coast), where you start (the airfield's pad, a resupply post up on a ridge, a forward refuelling point), the state of the line you cross (quiet, under attack, or hit as you fly over), the route and how many BETA waves are on it, what the satellite finds (an exact fix, a vague search area, a late fix, or nothing: find them yourselves by watching your laser ceiling), whether the artillery fires for you, how you get out (the bombing run, holding the line till relieved, or an extraction that goes wrong), and sometimes an extra order to help the line afterwards. **Nobody sees the roll**: Col. Kuze briefs only what command knows; the rest you find out on the way.
  - **The wave is on the move:** the Laser-class and the herds round them aren't waiting for you: from the moment you launch they're marching on the army's line (that's why you're sent). The briefed area, the satellite's fix and the search area move with them, so the sooner you get there, the further from the line you meet them. When your flight gets close they turn on you and come faster. Dawdle long enough and the wave reaches the line and assaults it.
  - **Artillery and the laser window:** every Laser-class that shoots (at you, a wingmate, or a shell) has to recharge before it can fire again: about 12 seconds (longer on the easier tiers: 18 s at C, 15 s at B; only 10 s at S). When there are guns, CP calls the fire mission while you're still on the way in, timed so the shells land just before you arrive: the Laser-class burn most of them out of the sky, and then they're recharging as you get there: the HUD says **LASERS RECHARGING**, the ceiling rises, your **flight leader** shouts **"They're recharging! NOW!"** (if you lead the flight, the HUD tells you instead: it's your call), and that's your moment to go in. Kill Laser-class and fewer shells get stopped next time. On C (and on B when the guns are available) the battery keeps firing on the far side of the group you're hunting while you go in, and checks fire if you get too close to where the rounds fall.
  - **The assault on the Laser-class:** the waypoint and its ring marker sit on the group you're hunting, labelled with how many Laser-class are left in it (**LASER-CLASS x4**); when a group is finished the marker moves to the next. Stand off a few hundred metres and shoot them out of the middle of the herd that screens them: they show up at rifle range. One hidden in a fold of the ground can't see you either: **pop up** (a short hop, a burst, straight back down before the charge-up completes; your wingmates do the same), ideally while they're recharging. Your wingmates call the odd kill, and each time a whole group goes down the flight leader barks how many groups are left ("One group down! Two left!", "That's the last group!"). If you lead the flight, the count is yours to keep. When the last one dies the sky opens: CP's call, the flight's cheer, the red ceiling hologram lifts away, and the flight breaks out low and fast.
  - **Your wingmates live by the same ceiling.** An AI wingmate who rises above it is seen, charged and shot down like you would be, and that death is for good. They know it: they hug the ground, ease down before a ridge, and pop chaff (one load each, like yours) when a Laser-class starts charging on them.
  - **Fuel and ammo:** the flight leader watches the flight's lowest tank. **JOKER** is a warning; at **BINGO** (enough to get home, never below 5 %) or when the flight is out of ammo (you alone running dry doesn't count while a wingmate still has a real load), the leader calls the withdrawal: before the last Laser-class falls that aborts the hunt; on the line afterwards you're recalled. If you're the flight leader in co-op, it's your call: **O** calls RTB.
- **Refugee Extraction:** a town is evacuating and the BETA are coming. Hold them off the streets and the road out while buses and army trucks (and at Minato, ships) take the people away. Also **rolled every time**: the map, the town (Nakamura or Kamiyama on Kitayama; Hamamachi, Nishihama or the port of Minato on the coast), where you start (the airfield, a FARP, or already on station over the town with a part-used tank), which way they come (one direction, two, or out of the sea behind the town), who's there to help (an armoured company on the outskirts, a battery on call, both, or nobody), what goes wrong (a convoy breaks down on the road, a Destroyer-class charge takes the bridge and the convoys detour across the fields, Laser-class set up on the high ground and close the sky, civilians get trapped in a street, a Grappler-class pack gets into the town), and how it ends (escorting the last convoy out, holding Minato's quay until the ships sail, or holding until the last convoys have gone and falling back). Col. Kuze briefs what's known; the rest comes up in flight.
  - **Every civilian counts.** The **EVACUATION** panel (top centre) shows how many are **OUT** of how many, and the bar: out (cyan), on the road (amber), waiting at the square, still in their streets, killed (red), left behind. **NEXT CONVOY** counts down to the next departure. A convoy leaves with whoever has reached the square; a bus that's destroyed takes everyone aboard with it.
  - **Readable threats:** the town's evacuation control calls which side is breaking ("THE NORTH SIDE IS BREAKING", "BETA IN THE SQUARE"), the HUD flashes it, and the beat's waypoint goes to the worst spot. Destroyer-class charges go for the road: catch them before the convoys do. A datalink inset (bottom right) shows key moments elsewhere: a bus hit, the army's position overrun, the trapped street, the last convoy rolling, the ships casting off.
  - **Ammo:** an army ammunition truck is parked off the road out of town, ~650 m from the town. It's always on the **minimap** (a green crate). When you're low on rounds the crate blinks and is named, a **landing spot** (a column of chevrons and a pad) stands beside the truck, and the HUD gives its bearing and distance; the first time anyone in the flight runs low, your flight lead (or CP) reminds everyone where it is. **Land beside it and stand still for about 5 seconds** to rearm (once every 45 s; the spot turns green while you're on it). Your AI wingmates top up there too. While it lives, running dry doesn't send the flight home; if the BETA destroy it, nobody rearms.
  - **The last convoy** is no Sunday drive: it **stops** when BETA are on the road ahead (the driver yells it; get ahead of it and clear the road; it won't wait forever and will try to push through), a pack comes **out of the fields** onto the road ahead, the lead bus can **stall** (they only get it going while nothing's on them), and once the road's clear the drivers **floor it**. Evacuation control and CP count them home.
  - The crowds walk the town's real streets to the square and the convoys queue on the road out (nobody walks through houses any more).
  - **Bingo still applies, and it hurts:** recalled at bingo fuel (or dry with the truck gone) means leaving the town, and whoever is still in it. The debrief lists the people **SAVED**, **KILLED**, **LEFT BEHIND** and still on the road, the convoys out and lost. **VICTORY** needs the evacuation run to its end with the flight still there, at least 60 % of the town out, and nobody in the flight lost; seen through with fewer out (or someone lost) it's a **PYRRHIC VICTORY** ("48% SAVED"); only withdrawing (or the flight breaking off after you die) is a FAILURE.
- Other operations and training.

**Choosing the difficulty (the board's DIFFICULTY row):** a sortie has tiers **D / C / B / A / S** (hover a letter for its description; the chosen one's line shows under the row). Each sortie type says which it offers: Laserjagd has no D ("Laserjagd is never easy"). The default is **B**.
- **C:** as comfortable as it gets, still a real fight: an exact satellite fix, the best artillery the map allows (and firing on the Laser-class while you go in), a quiet line, the short route, the bombers on the way out, **8 Laser-class** (two groups) in a thin screen with few Destroyer-class, fewer BETA, and the longest laser window (18 s recharge, 3 s charge-up). Little is left to chance.
- **B:** some randomness: the support is mixed, the fix may be vague or late (rarely none), **8 or 12 Laser-class** in a moderate screen, moderate waves, a slightly longer laser window (15 s). Surprises possible.
- **A:** dangerous and random, weighted toward the bad roll: no or late fix, a line under attack, the long routes and more waves, an extraction that goes wrong. **12 Laser-class**. Death likely.
- **S:** aces only: no guns, no satellite, the line hit as you cross, the longest route with every wave, the way out compromised, a **hidden reserve group** behind the wave (16 Laser-class), denser, faster BETA with more Destroyer-class round the Laser-class, and the shortest laser window (10 s recharge, 2.2 s charge-up). Completable, by an excellent pilot.
- Within a tier the details are still a hidden roll. Whoever primes the sortie picks the tier; in multiplayer the rest of the lobby sees it read-only. Cancel the sortie to change it.
- **After the mission** you fly part of the way home yourself (follow the leader, or **F** for the formation lock) while the flight talks it down: relief and jokes after a clean win, quiet and a lost wingmate's name after losses, bitterness after a withdrawal, then CP's verdict, and the debrief fades in after about 30-45 seconds (**Backspace** skips straight to it). On the way out from a bombing run you don't wait around: the flight withdraws low and fast back toward the line while the bombers come in behind you. When the debrief comes up the mission stops: no more radio, no battle noise behind the stats.
- The tier goes on the record: the debrief header (**LASERJAGD - A TIER**), the ticker and MISSION WATCH, the base's sortie log, and your pilot's record (tier x result).

Your generated **wingmates** in sorties are persistent characters with names, faces and voices. **If they die, they're gone for good**: they go on the memorial, and a new recruit takes their place.
- They talk to each other by callsign. In the quiet stretches (a long transit, holding, after a fight dies down) two of them may trade a few lines: nerves, food, home, the dead, a jab at someone's landing, or what the flight has just learnt about the mission. Never in a fight, never over an order.
- When one of them dies, the others scream their name.

**If you die in a sortie, the war doesn't stop.** After SIGNAL LOST comes an **AFTER-ACTION**: CP calls your flight for a report, and you hear what happened to them without you, on a datalink board over the black. Their fate is worked out from how things stood when you went down: how deep in BETA country you were, the state of each machine (damage, Tank-class on it, propellant to get home, ammo), the BETA around them, how many Laser-class were left, the threat level and how experienced they are. Usually the flight breaks off and runs for the line, and not everyone makes it. Deep in, it's grim; near the line, most get out. Very rarely they press on and finish the job for you. The debrief shows each wingmate's fate (KIA and how, or EXTRACTED) and the mission status that follows from it. Those deaths are as permanent as any other. **Backspace** skips to the debrief. In co-op this happens only when the last human pilot is down: while one of you still flies, the sortie goes on for real. Story missions keep their own endings.

**Choosing your wing (the board's WING section):** for a sortie, the board lists the three AI slots (01-03) and who flies each. It's pre-filled: Zero wing (Kagari, Tsukikage, Hayabusa) in their own slots while they live, then the most experienced pilots. Click a slot (or Tab to it and press Enter) to open its pick list: each pilot's portrait, callsign, name, sorties and kills (a heart if you're dating her). Pick someone else, or **LEAVE EMPTY** for a smaller, harder flight.
- Zero wing only fly their own slot numbers (Kagari 01, Tsukikage 02, Hayabusa 03). The other pilots fit any slot.
- **You can't fly alone:** with no other human pilot in the lobby, at least one wingman has to come.
- Pilots out on someone else's sortie can't be picked.
- The pilots you pick leave the lounge for the briefing room and fly with you. To get her answer after you ask her out, bring her.
- Whoever primes the sortie picks the wing, and can change it until the launch countdown. In multiplayer, human pilots take their own slots first.
- Story missions show their wing **locked**: they always fly their canon cast.

**Choosing your flight callsign (the board's FLIGHT CALLSIGN):** next to the WING, a sortie picks the name the radio calls your flight: "Hayate-2, break left!", "Hayate, weapons free!". Click it for the list: TAKA (the default), ZERO, HAYATE, SHIGURE, OBORO, HOMURA, TSURUGI, MOZU, FUKURO, VIPER, WRAITH, BANSHEE, HALBERD. Every voice on the radio says it, the HUD tags your wing with it (HAYATE-2), and the debrief and records name the flight. Whoever picks the WING picks it. Story missions keep their own flight (HOTARU, ZERO), shown locked. Your wingmates' own callsigns stay theirs: the flight name is how the radio addresses you.

---

## 10. The Lounge

- Walk around with **W/A/S/D**, interact with **E**.
- **Esc** (with nothing else open): the menu: SETTINGS, MAIN MENU, QUIT TO DESKTOP.
- **Talk to pilots** (an AI chat with each character's personality).
- **BETA-BASH** card game, **PeepMaster** music.
- **Mission board:** pick and ready a mission. Your briefer gives an animated briefing on the briefing-room projector (**Space** = next, **Left** = back, **Esc** = skip).
- **MISSION WATCH** terminal: watch a sortie in progress and chat with pilots in the field.
- **The hangar and the TSF TERMINAL:** take the stairs south from the lounge down to the hangar, where your TSF stands in the bay. The **TSF TERMINAL** is the glowing green computer on the workbench to the right of the stairs as you come down. Walk up to it and press **E**: pick a preset or your own armour / trim / accent colours, a camouflage pattern, decals on each slot and your rifle (the Type-18A is the standard issue; its first model stays on the list as **T-18A MK.I (OLD)**). Your machine in the bay repaints as you go, and the scheme is saved and shown to the rest of the wing. (During the prologue the trainers keep Hotaru Flight's paint; the terminal opens once you have your own pilot.)
- **Hall of Heroes / memorial wall:** every pilot who died, with their name and face (dimmed, a black mourning ribbon across the corners). The debrief shows your flight's faces beside their names the same way: the dead as the Hall shows them.
- **Debug scenes** (main menu > DEVELOPER MENU > DEBUG SCENES): preset test scenarios.

---

## 11. Multiplayer (co-op)

- Main menu > **MULTIPLAYER**: **HOST WING** or **JOIN WING** (server browser). Optional password.
- The host's PC runs the game; the host opens UDP ports 7777–7778 (UPnP tries automatically).
- **Everyone must run the same build version.** Different versions won't connect.
- In the Lounge, players can chat, watch each other's sorties, and launch together or separately.

---

## 12. Settings, graphics and performance

**SETTINGS** (main menu, or Esc > SETTINGS in a sortie or the base):

- **GRAPHICS**: the presets, every picture option, the window, the FPS cap.
- **AUDIO**: master volume, **music volume**, **music** on / off, **voice acting**, **radio voices** (OFF: the radio is text only), system voice, mode callouts, subtitles.
- **GAMEPLAY**: your TSF, the flight plan, formation lock, jump mode style, flight 2's sorties.
- **HUD & CAMERA**: field of view, camera shake, motion blur and speed effects, the HUD's style, the cockpit's layout and screens.
- **CONTROLS**: every key and mouse button.
- **CONTROLLER**: aim speed, inverted aim, which stick aims, the sticks' dead zone, and which button does what.
- **AI CHAT**: your own AI service (OpenRouter, Ollama, Ollama Cloud, or any OpenAI-style one) and its model (optional).
- **LOGS / BUG REPORTS** (main menu only).

**SETTINGS > GRAPHICS**. Mouse or keyboard: up / down pick a row, left / right (or Enter / click, right-click back) change it, Esc closes. Everything is saved as you go and applies at once unless it says "applies next mission". The settings are your machine's only: in multiplayer nobody else is affected, and nothing here changes the game itself (what exists, what's simulated, what's sent over the network).

**PRESET** sets every QUALITY option; change any one and it reads **CUSTOM**. **F6** in a sortie steps to the next preset (with a toast).

| | LOW | RETRO (default) | SHARP | NATIVE |
|---|---|---|---|---|
| Render resolution | 640x360 pixels | 854x480 pixels | 2/3 window | full window |
| Anti-aliasing | off | off | MSAA 2x | MSAA 4x |
| Shadows | off | off | off | off |
| View distance | 14 km | 24 km | 24 km | 24 km |
| Model detail (TSF / BETA LOD) | short | standard | far | farthest |
| Swarm zoom detail | off | standard | standard | standard |
| Building detail | 260 m | 520 m | 520 m | 520 m |
| Gore & debris | reduced | full | full | full |
| Particles | reduced | full | full | full |
| Crowd density | half | full | full | full |
| Vegetation (tree draw distance) | 2.6 km | 3.5 km | 3.5 km | 3.5 km |
| Cockpit screens | low (x0.75, 20 Hz) | standard (30 Hz) | high (x1.5) | max (x2) |

**LOW** is for weaker PCs (mostly a lighter GPU load: a quarter of the pixels, no MSAA, smaller sensor screens refreshed less often, shorter detail distances, fewer effects).

QUALITY options (what each costs):
- **Render resolution**: the world view's resolution, the biggest GPU cost. The pixel modes keep the hard-pixel retro look; the window modes are smooth.
- **Anti-aliasing**: OFF / FXAA (nearly free, softer) / MSAA 2x / 4x (GPU).
- **Shadows**: OFF / LOW (150 m) / HIGH (500 m) sun shadows from the machines. GPU and draw calls; off is the original look.
- **View distance**: 8 / 14 / 24 km drawn (distance fog hides the edge). Every BETA is still there, just not drawn past it.
- **Model detail**: how far TSFs and BETA keep their full meshes before simpler ones (triangles).
- **Swarm zoom detail**: extra BETA detail inside the optical zoom inset (Z).
- **Building detail**: how far facades keep their windows, signs and wear (towns).
- **Gore & debris**: chunks, blood and ichor. **Particles**: sparks, dirt, scraps, BETA dust, chaff glitter (chaff blocks beams exactly the same).
- **Crowd density**: civilian figures drawn in refugee missions; the same people are simulated, each figure stands for more of them. Applies next mission.
- **Vegetation**: how far trees are drawn (they still stop rounds at any range).
- **Cockpit screens**: the side and chin sensor screens' resolution and refresh.

DISPLAY options (the presets leave these alone): **VSync** on / off, **FPS cap** 30 / 60 / 90 / 120 / 144 / unlimited, **Window mode** windowed / borderless / fullscreen, **FPS counter** off / on (FPS and frame time) / detailed (CPU, GPU, draw calls and the mission's own cost breakdown), **36 mm casings** on / off. The cockpit's field of view (66-86, 74 default) is under HUD & CAMERA.

Saved in `user://settings.cfg` (`[display] quality`, `[graphics]` one key per option). For tests: `--quality=low|retro|sharp|native` and `--gfx=key:id,...` (e.g. `--gfx=crowd:quarter,fps:detailed`) override for one run without saving; `--gfx-bench=low,native[@secs[@warmup]]` switches presets back and forth in one scene and prints the frame times per preset at `--quit`.

The game targets a steady 60 fps. Huge battles with thousands of BETA are normal.

---

## 13. Tips for new pilots

- Do the prologues. The controls are deep, but once they click, the flow is great: **Ctrl** to blast off into NOE, **Q+D** to whip round, open up on the pintles.
- Fly NOE with **X (terrain follow)** on until you're confident.
- Watch the **CEIL** number constantly near lasers. If it goes red, **C**.
- Against Destroyers: NOE past them → **Space, Space** or **X** for jump mode → **Q+D** pivot → shoot their backs.
- Against Grapplers: keep moving sideways. When it rears up, **Alt + A/D** dodge, then punish it.
- Keep moving when Tank-class are around. Standing still invites them to latch on. Hanging in the air over them is no safer: they leap about 25 m.
- Three or more on the hull: hold boost to stay up, then shake them off or get a wingmate to shoot them off before the units overheat.
- Save propellant: walk when you can, hover only when you must.
- It's meant to be hard. Losing is part of it.

---

## 14. Glossary

- **TSF:** Tactical Surface Fighter (your mech).
- **BETA:** the alien enemy.
- **NOE:** Nap-Of-the-Earth (low terrain-hugging flight).
- **HAF:** High Altitude Flight.
- **CP:** Command Post (HQ on the radio).
- **Laserjagd:** "laser hunt", a mission to destroy the Laser-class that hold the sky.
- **Laser-class group / wave:** the Laser-class move with the BETA in groups of four (a herd screening each); the whole lot you're sent after is a mobile **wave** (レーザー級の群れ), not a fixed nest.
- **Pintles:** the shoulder-mounted 120 mm cannons.
- **Breach:** BETA breaking into a downed TSF's cockpit.
- **Hotaru Flight:** "Fireflies", the rookie squad of the prologue.
- **Zero wing:** Captain Kurenai's wing, the player's unit after the prologue.
