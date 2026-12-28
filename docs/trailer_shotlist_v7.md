# Never Die in Vain: trailer v7, shot list

Master: `builds/trailer/ndiv_trailer_v7.mp4` in the main checkout (2:19.8, 1920x1080, 60 fps, H.264 + AAC 256k, -14.1 LUFS integrated, -5.7 dBTP true peak; 451 MB, too big for the repo). Contact sheet: `deliverables/trailer_v7/contact_sheet_v7.jpg`. Cut list: `tools/trailer/cut_v7.json` (v6's captures, nothing re-shot). Plan: `docs/trailer_plan_v7.md`.

Changed from v6 (the picture up to 1:55.62 is v6's; the mix is new throughout):
- 1:55.62 weavelow runs a full bar (to 1:58.39, was 1:57.00), so the death starts on the half-bar.
- 1:58.39-2:01.89 the death from the seat (midfight @ 0.25 s, its game sound +6 dB over v6): guns firing; "Overpowered" plays its bar-42 stop chord at 1:59.78 and rings out, faded to nothing by 2:01.6 (before the next phrase's riser); the Laser-class beam burns through the canopy and on its hit (2:01.89) the picture and ALL sound hard-cut to black.
- 2:01.89-2:04.92: true silence on black (digital zero in the delivered AAC from 2:01.887 to 2:04.921, 3.03 s; the picture pure black to 2:05.85).
- 2:04.89 NDIV-2 flares in from its 0:14; NEVER / DIE / IN / VAIN on black on its beats (2:05.85-2:07.11); the new key art (the title painted in, so no second title is laid over it) slams in on its hit at 2:07.53; the fan-game lines from 2:09.0; fade out to 2:19.84.
- "...Signal lost." (the subtitle card and the CP radio line) removed.
- No music ducking anywhere (fg_duck 0): the story lines cut through with a presence EQ (high-pass 160 Hz, +1.5 dB at 1.2 kHz, +5 dB at 3 kHz, +2 dB shelf over 6.5 kHz) and +2 dB more level. The background chatter still dips under the story lines (radio under radio, not the music).
- NDIV-2 +4 dB (the title had come out ~4 dB under v6's without loudnorm's lift).
- Loudness: one static gain over the whole mix (the silence gated out of the measurement) and a limiter; no loudnorm.

Music: "Overpowered" from 0 s (edit time = track time, bars every 2.774 s from 0:03.26) to its bar-42 stop chord (1:59.78), faded out by 2:01.6; silence; "NDIV-2" (the menu's track) from its 0:14 at 2:04.89, its hit (0:16.64) at 2:07.53.

| # | In | Out | Shot | Source (capture @ in-point) |
|---|---|---|---|---|
| 1 | 0:00.00 | 0:03.26 | Card: JAPAN  1998 | text card |
| 2 | 0:03.26 | 0:06.04 | The fleet off the coast at dusk | fleet @ 0.60 s |
| 3 | 0:06.04 | 0:07.42 | Capt. Kurenai's briefing projector | brief @ 29.60 s |
| 4 | 0:07.42 | 0:08.81 | The lounge hub (the only lobby shot) | lounge @ 13.00 s |
| 5 | 0:08.81 | 0:11.58 | Carrier: a TSF rides the elevator up | carelev @ 4.00 s |
| 6 | 0:11.58 | 0:14.36 | The TSF carrier at sea, TSFs on deck | cardeck @ 9.60 s |
| 7 | 0:14.36 | 0:17.13 | REFUGEE EXTRACTION: the evacuation buses at the muster lot | reflot @ 11.00 s |
| 8 | 0:17.13 | 0:18.52 | REFUGEE EXTRACTION: civilians walking in to the buses | refcrowd @ 4.40 s |
| 9 | 0:18.52 | 0:19.91 | The front line: infantry waiting in the fire trench | trench @ 1.00 s |
| 10 | 0:19.91 | 0:21.29 | The army: a tank column through the village / the line | allies @ 3.00 s |
| 11 | 0:21.29 | 0:22.68 | The fleet off the coast at dusk | fleet @ 3.90 s |
| 12 | 0:22.68 | 0:25.45 | Cockpit start-up: the system check | boot @ 1.40 s |
| 13 | 0:25.45 | 0:26.84 | From the seat: the hands on the controls | hands @ 4.40 s |
| 14 | 0:26.84 | 0:28.23 | The army: a tank column through the village / the line | allies @ 48.60 s |
| 15 | 0:28.23 | 0:31.00 | Carrier lift-off on the jump units | carlift @ 14.20 s |
| 16 | 0:31.00 | 0:33.78 | Chase off the carrier deck | carchase @ 15.60 s |
| 17 | 0:33.78 | 0:36.55 | LASERJAGD's bomber stream overhead (no bombs) | stream4 @ 13.40 s |
| 18 | 0:36.55 | 0:39.33 | Long lens: the wing at NOE | trtele @ 4.60 s |
| 19 | 0:39.33 | 0:42.10 | Dolly: the wing at NOE, the dust wash | trdolly @ 2.40 s |
| 20 | 0:42.10 | 0:44.87 | Chase: low over the herd | noechase @ 3.00 s |
| 21 | 0:44.87 | 0:47.65 | Top-down: the wing over the herd | noetop @ 3.30 s |
| 22 | 0:47.65 | 0:50.42 | Shiden Flight (UN BLUE) at NOE, long lens | shtele @ 1.50 s |
| 23 | 0:50.42 | 0:53.20 | Shiden Flight (UN BLUE), dolly | shdolly @ 2.00 s |
| 24 | 0:53.20 | 0:55.97 | A Royal Guard flight (purple) at NOE, chase | gdchase @ 2.50 s |
| 25 | 0:55.97 | 0:58.75 | Kurenai's wing, crane up over the farmland | zrcrane @ 1.80 s |
| 26 | 0:58.75 | 1:00.13 | Dolly over the herd | noedolly @ 3.30 s |
| 27 | 1:00.13 | 1:01.52 | The Royal Guard flight passes over the camera | gdunder @ 1.00 s |
| 28 | 1:01.52 | 1:02.91 | NOE over the woods | woods @ 10.20 s |
| 29 | 1:02.91 | 1:04.29 | From the seat: into the herd at NOE | noefp @ 3.00 s |
| 30 | 1:04.29 | 1:07.07 | Crane: the wing heading in | trcrane @ 2.00 s |
| 31 | 1:07.07 | 1:08.45 | Shiden Flight (UN BLUE) at NOE, long lens | shtele @ 8.00 s |
| 32 | 1:08.45 | 1:09.84 | A Royal Guard flight (purple) at NOE, chase | gdchase @ 5.50 s |
| 33 | 1:09.84 | 1:11.23 | The lone ace (RED ACE), dual Type-79s, standing as the herd charges | lonelow2 @ 8.60 s |
| 34 | 1:11.23 | 1:12.62 | The lone ace's two blades, the Destroyer-class line charging | loneside @ 9.70 s |
| 35 | 1:12.62 | 1:15.39 | The pilots on the comms screen, half a beat each: TSUKIKAGE, HAYABUSA, ASAKURA, KIRISHIMA, 1LT. TACHIBANA, ACE, KAGARI, CAPT. KURENAI | assets/portraits (edit.py render_portraits) |
| 36 | 1:15.39 | 1:18.16 | THE DROP: chasing the wing weaving low through the herd (camera banking) | weavechase @ 4.40 s |
| 37 | 1:18.16 | 1:19.55 | From the seat: weaving through the herd | weavefp @ 4.50 s |
| 38 | 1:19.55 | 1:20.94 | Low under a weaving TSF over the herd | weavelow @ 6.00 s |
| 39 | 1:20.94 | 1:22.33 | Back to back: Kurenai's wing and the Royal Guard in a ring, firing outward | ringorbit @ 4.00 s |
| 40 | 1:22.33 | 1:23.71 | Kurenai's wing fights a mixed herd (over the shoulder) | brzero @ 11.00 s |
| 41 | 1:23.71 | 1:25.10 | From the seat: NOE under the Fort-class | fortfp @ 2.20 s |
| 42 | 1:25.10 | 1:27.87 | The Fort-class, the wing racing past, a TSF hoisted on its stinger | fortlow @ 4.20 s |
| 43 | 1:27.87 | 1:29.26 | Army rocket launcher ripple-firing | allymlrs @ 16.80 s |
| 44 | 1:29.26 | 1:30.65 | Army howitzer battery firing | allyhow @ 3.30 s |
| 45 | 1:30.65 | 1:32.04 | Battleship broadside along the barrels | fleetbar @ 6.15 s |
| 46 | 1:32.04 | 1:33.42 | Holding the line: 02 firing and hopping as the charge hits | lineshld @ 11.40 s |
| 47 | 1:33.42 | 1:34.81 | Holding the line: Kurenai's wing and Shiden Flight on their posts, the Destroyer-class line arriving | linelow @ 8.60 s |
| 48 | 1:34.81 | 1:36.20 | Type-79 cuts against Grapplers (AI ace) | bladeside @ 6.00 s |
| 49 | 1:36.20 | 1:37.58 | Type-79 over the shoulder (AI ace) | bladeace @ 6.30 s |
| 50 | 1:37.58 | 1:38.97 | Shiden Flight fights (whip orbit) | brshiden @ 11.50 s |
| 51 | 1:38.97 | 1:40.36 | The Royal Guard flight fights (low) | brguard @ 11.00 s |
| 52 | 1:40.36 | 1:41.75 | The ring, over 02's shoulder | ringlow @ 14.50 s |
| 53 | 1:41.75 | 1:43.13 | The fleet's shells landing on the BETA-held beach | fleet @ 17.00 s |
| 54 | 1:43.13 | 1:44.52 | An army tank firing into the charge | allymbt @ 53.60 s |
| 55 | 1:44.52 | 1:45.91 | SEARCH AND DESTROY, ASAGIRI: long lens over the paddies | sndhtele2 @ 5.20 s |
| 56 | 1:45.91 | 1:47.29 | ASAGIRI: contact | sndhunt @ 20.30 s |
| 57 | 1:47.29 | 1:47.99 | The ring, over 02's shoulder | ringlow @ 16.90 s |
| 58 | 1:47.99 | 1:48.68 | Destroyer-class line charging the camera | dfront @ 4.60 s |
| 59 | 1:48.68 | 1:49.37 | Whip orbit: a boost hop in the brawl | brwhip @ 9.40 s |
| 60 | 1:49.37 | 1:50.07 | From the seat: Type-79 drawn, under the Fort-class's legs | fortsword2 @ 1.70 s |
| 61 | 1:50.07 | 1:50.76 | Blades drawn on order | bladeorder @ 10.40 s |
| 62 | 1:50.76 | 1:51.45 | Low: a TSF vaulting the herd | brlow @ 9.40 s |
| 63 | 1:51.45 | 1:52.84 | Back to back: Kurenai's wing and the Royal Guard in a ring, firing outward | ringorbit @ 16.60 s |
| 64 | 1:52.84 | 1:54.23 | The Fort-class, the wing racing past, a TSF hoisted on its stinger | fortlow @ 5.60 s |
| 65 | 1:54.23 | 1:55.62 | Over the shoulder: rifle and 57 mm into the charge | brshld @ 8.00 s |
| 66 | 1:55.62 | 1:58.39 | Low under a weaving TSF over the herd | weavelow @ 11.00 s |
| 67 | 1:58.39 | 2:01.89 | THE DEATH: from the seat mid-fight, guns firing under the music's fade, the Laser-class beam burns through the canopy; HARD CUT to black and silence on the hit | midfight @ 0.25 s |
| 68 | 2:01.89 | 2:19.84 | Black: 3.0 s of true silence (2:01.89-2:04.89); NDIV-2 flares in, NEVER / DIE / IN / VAIN on its beats, the key art (title painted in) slams in on its hit (2:07.53), the fan-game lines | assets/ui/title_bg.png |

Foreground radio (subtitled): "Dinner's on me tonight. All of us, together!" 0:09.0; 01 "All units, on me. Low and fast..." 0:28.4; "Laser-class! All units, get down!" 0:47.4; Capt. Kurenai "Here they come! All units, on me!" 1:09.9 (into the drop); the sergeant "Hold the line, you bastards!" 1:27.6; "They're through the wire! Fix bayonets!" 1:37.6; 02 "They're on me!" 1:48.6. Background: 33 trailer radio lines (deck PA, launch control, HQ, AWACS, the fleet, the army nets), panned, dipped under the story lines. Every radio take's squelch is cut by edit.py's declick, as in v6. The ACE (frog-headed) portrait stays in the comms-screen beat as in v6.
