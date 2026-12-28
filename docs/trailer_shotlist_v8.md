# Never Die in Vain: trailer v8, shot list

Master: `builds/trailer/ndiv_trailer_v8.mp4` in the main checkout (2:19.83, 1920x1080, 60 fps, H.264 + AAC 256k, -14.1 LUFS integrated, -4.5 dBTP true peak, LRA 8.1 LU; too big for the repo). Contact sheet: `deliverables/trailer_v8/contact_sheet_v8.jpg`. Cut list: `tools/trailer/cut_v8.json`. Plan: `docs/trailer_plan_v8.md`. New captures: `tools/trailer/shots_v8.sh` (scenes: `tools/trailer/scenes_v8.py`, trailer_scenes.json tr8_*).

Changed from v7 (the Developer's v7 notes):
- Mix: the radio sits inside the music, never over it (still no ducking). The story lines (fg) are 7 dB down on the bus with a gentler presence EQ (high-pass 160 Hz and +2.5 dB at 3 kHz only); the 0:09 line ("Dinner's on me tonight") 5 dB down on top of that, the sergeant and the lasers call 3 dB, the others 2 dB; the background chatter 2 dB down. Every story line now measures 4.4-6.5 dB under the music (broadband RMS over the line; v7: 3.8-7.6 dB OVER it) and within -1 to +2.5 dB of it in the 1-4 kHz speech band (v7: +8.6 to +13.9), so it reads inside the track; the subtitles carry the words.
- 0:19.91 the tank column (the bobbing commander) is out: the refugee buses rolling out instead.
- 0:22.68-0:28.23 the cockpit start-up runs a full bar longer: the system check, then the HUD comes up on a quiet field and holds (the hands-with-the-herd shot and the second tank shot are gone); 0:28.23 the carrier lift-off with no white flash. The music leads into the launch.
- 0:50.42-0:57.36 the army's rockets, the howitzers, the battleship broadside and the shells landing on the beach moved up into the breakdown after "Laser-class! All units, get down!" (the opening barrage); out of the post-drop. The tank firing into the charge is gone.
- 1:15.39-1:55.62 after the drop: 58 shots in 40 s, cut on the beat (0.69 s) with half-beat (0.35 s) bursts at phrase ends; mostly v8's new captures (marked NEW).
- Kept from v7: everything else; the ending from 1:55.62 (weavelow, the death from the seat, the hard cut, 3.03 s of digital silence 2:01.887-2:04.921, NDIV-2, NEVER / DIE / IN / VAIN on black, the key art, no "Signal lost"), the Ace portrait, the separate picture / audio encode.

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
| 10 | 0:19.91 | 0:21.29 | REFUGEE EXTRACTION: the buses rolling out | refbus @ 11.00 s |
| 11 | 0:21.29 | 0:22.68 | The fleet off the coast at dusk | fleet @ 3.90 s |
| 12 | 0:22.68 | 0:28.23 | Cockpit start-up: the system check | boot @ 1.40 s |
| 13 | 0:28.23 | 0:31.00 | Carrier lift-off on the jump units | carlift @ 13.20 s |
| 14 | 0:31.00 | 0:33.78 | Chase off the carrier deck | carchase @ 15.60 s |
| 15 | 0:33.78 | 0:36.55 | LASERJAGD's bomber stream overhead (no bombs) | stream4 @ 13.40 s |
| 16 | 0:36.55 | 0:39.33 | Long lens: the wing at NOE | trtele @ 4.60 s |
| 17 | 0:39.33 | 0:42.10 | Dolly: the wing at NOE, the dust wash | trdolly @ 2.40 s |
| 18 | 0:42.10 | 0:44.87 | Chase: low over the herd | noechase @ 3.00 s |
| 19 | 0:44.87 | 0:47.65 | Top-down: the wing over the herd | noetop @ 3.30 s |
| 20 | 0:47.65 | 0:50.42 | Shiden Flight (UN BLUE) at NOE, long lens | shtele @ 1.50 s |
| 21 | 0:50.42 | 0:53.20 | Army rocket launcher ripple-firing | allymlrs @ 16.80 s |
| 22 | 0:53.20 | 0:54.58 | Army howitzer battery firing | allyhow @ 3.30 s |
| 23 | 0:54.58 | 0:55.97 | Battleship broadside along the barrels | fleetbar @ 6.15 s |
| 24 | 0:55.97 | 0:57.36 | The fleet's shells landing on the BETA-held beach | fleet @ 17.00 s |
| 25 | 0:57.36 | 0:58.75 | Kurenai's wing, crane up over the farmland | zrcrane @ 1.80 s |
| 26 | 0:58.75 | 1:00.13 | A Royal Guard flight (purple) at NOE, chase | gdchase @ 2.50 s |
| 27 | 1:00.13 | 1:01.52 | The Royal Guard flight passes over the camera | gdunder @ 1.00 s |
| 28 | 1:01.52 | 1:02.91 | NOE over the woods | woods @ 10.20 s |
| 29 | 1:02.91 | 1:04.29 | From the seat: into the herd at NOE | noefp @ 3.00 s |
| 30 | 1:04.29 | 1:07.07 | Crane: the wing heading in | trcrane @ 2.00 s |
| 31 | 1:07.07 | 1:08.45 | Shiden Flight (UN BLUE) at NOE, long lens | shtele @ 8.00 s |
| 32 | 1:08.45 | 1:09.84 | A Royal Guard flight (purple) at NOE, chase | gdchase @ 5.50 s |
| 33 | 1:09.84 | 1:11.23 | The lone ace (RED ACE), dual Type-79s, standing as the herd charges | lonelow2 @ 8.60 s |
| 34 | 1:11.23 | 1:12.62 | The lone ace's two blades, the Destroyer-class line charging | loneside @ 9.70 s |
| 35 | 1:12.62 | 1:15.39 | The pilots on the comms screen, half a beat each: TSUKIKAGE, HAYABUSA, ASAKURA, KIRISHIMA, 1LT. TACHIBANA, ACE, KAGARI, CAPT. KURENAI | assets/portraits (edit.py render_portraits) |
| 36 | 1:15.39 | 1:16.78 | THE DROP: chasing the wing weaving low through the herd (camera banking) | weavechase @ 6.00 s |
| 37 | 1:16.78 | 1:17.47 | NEW: burn-and-turn: chasing the wing as they whip round 180 and fly backwards firing into the herd | flipchase @ 4.30 s |
| 38 | 1:17.47 | 1:18.16 | NEW: from the seat: Q+D / A+E burn-and-turns, a Q+E spin, hard banked rolls, guns firing | bntfp @ 1.30 s |
| 39 | 1:18.16 | 1:18.86 | NEW: burn-and-turn from ahead: a TSF flying backwards at the camera, guns on the herd | flipfront @ 2.40 s |
| 40 | 1:18.86 | 1:19.55 | From the seat: weaving through the herd | weavefp @ 4.50 s |
| 41 | 1:19.55 | 1:20.25 | NEW: burn-and-turns and spins, broadside | flipside @ 3.00 s |
| 42 | 1:20.25 | 1:20.94 | Type-79 cuts against Grapplers (AI ace) | bladeside @ 9.40 s |
| 43 | 1:20.94 | 1:21.63 | NEW: sword frenzy over the shoulder, dual Type-79s among the Grapplers | frzshld @ 10.80 s |
| 44 | 1:21.63 | 1:22.33 | Back to back: Kurenai's wing and the Royal Guard in a ring, firing outward | ringorbit @ 4.00 s |
| 45 | 1:22.33 | 1:23.02 | NEW: from the seat: Q+D / A+E burn-and-turns, a Q+E spin, hard banked rolls, guns firing | bntfp @ 5.40 s |
| 46 | 1:23.02 | 1:23.71 | NEW: top-down: a TSF spinning over the herd | fliptop @ 4.60 s |
| 47 | 1:23.71 | 1:25.10 | NEW: from the seat: a Destroyer-class charge dodged | ddfp @ 2.90 s |
| 48 | 1:25.10 | 1:25.79 | NEW: an ACE hopping out of a Destroyer-class charge | ddside @ 4.80 s |
| 49 | 1:25.79 | 1:26.14 | Low under a weaving TSF over the herd | weavelow @ 6.00 s |
| 50 | 1:26.14 | 1:26.49 | NEW: burn-and-turn: chasing the wing as they whip round 180 and fly backwards firing into the herd | flipchase @ 9.60 s |
| 51 | 1:26.49 | 1:27.18 | NEW: sword frenzy: an ACE with a Type-79 in each hand (whip orbit) | frzwhip @ 9.60 s |
| 52 | 1:27.18 | 1:27.87 | NEW: from the seat: dual Type-79 cuts and the double spin | swordfp @ 1.40 s |
| 53 | 1:27.87 | 1:28.57 | NEW: from the seat: dual Type-79 cuts and the double spin | swordfp @ 2.30 s |
| 54 | 1:28.57 | 1:29.26 | NEW: sword frenzy (RED ACE), low | frzlow @ 9.60 s |
| 55 | 1:29.26 | 1:30.65 | The Fort-class, the wing racing past, a TSF hoisted on its stinger | fortlow @ 4.20 s |
| 56 | 1:30.65 | 1:31.34 | From the seat: NOE under the Fort-class | fortfp @ 2.20 s |
| 57 | 1:31.34 | 1:32.04 | NEW: Shiden Flight (UN BLUE) burn-and-turns | flipsh @ 3.00 s |
| 58 | 1:32.04 | 1:32.73 | NEW: from the seat: both rifles firing on the boost | gunfp @ 1.00 s |
| 59 | 1:32.73 | 1:33.42 | Kurenai's wing fights a mixed herd (over the shoulder) | brzero @ 11.00 s |
| 60 | 1:33.42 | 1:34.12 | NEW: burn-and-turn from ahead: a TSF flying backwards at the camera, guns on the herd | flipfront @ 5.00 s |
| 61 | 1:34.12 | 1:34.81 | NEW: from the seat: Q+D / A+E burn-and-turns, a Q+E spin, hard banked rolls, guns firing | bntfp @ 6.60 s |
| 62 | 1:34.81 | 1:35.50 | Holding the line: 02 firing and hopping as the charge hits | lineshld @ 11.40 s |
| 63 | 1:35.50 | 1:36.20 | Holding the line: Kurenai's wing and Shiden Flight on their posts, the Destroyer-class line arriving | linelow @ 8.60 s |
| 64 | 1:36.20 | 1:36.89 | NEW: the Destroyer-class line charging past the wing | ddchase @ 7.00 s |
| 65 | 1:36.89 | 1:37.58 | Type-79 over the shoulder (AI ace) | bladeace @ 6.30 s |
| 66 | 1:37.58 | 1:38.28 | NEW: burn-and-turns and spins, broadside | flipside @ 4.60 s |
| 67 | 1:38.28 | 1:38.97 | NEW: sword frenzy (RED ACE), broadside | frzside @ 9.00 s |
| 68 | 1:38.97 | 1:39.66 | NEW: from the seat: Q+D / A+E burn-and-turns, a Q+E spin, hard banked rolls, guns firing | bntfp @ 8.60 s |
| 69 | 1:39.66 | 1:40.36 | NEW: burn-and-turn: chasing the wing as they whip round 180 and fly backwards firing into the herd | flipchase @ 1.60 s |
| 70 | 1:40.36 | 1:41.05 | Shiden Flight fights (whip orbit) | brshiden @ 11.50 s |
| 71 | 1:41.05 | 1:41.75 | The Royal Guard flight fights (low) | brguard @ 11.00 s |
| 72 | 1:41.75 | 1:42.44 | NEW: sword frenzy over the shoulder, dual Type-79s among the Grapplers | frzshld @ 12.60 s |
| 73 | 1:42.44 | 1:43.13 | NEW: top-down: a TSF spinning over the herd | fliptop @ 6.40 s |
| 74 | 1:43.13 | 1:43.83 | The ring, over 02's shoulder | ringlow @ 14.50 s |
| 75 | 1:43.83 | 1:45.21 | NEW: from the seat: a Destroyer-class charge dodged | ddfp @ 7.60 s |
| 76 | 1:45.21 | 1:45.91 | NEW: ACE pilots in the brawl, over the shoulder | aceshld @ 3.50 s |
| 77 | 1:45.91 | 1:46.60 | ASAGIRI: contact | sndhunt @ 20.30 s |
| 78 | 1:46.60 | 1:47.29 | NEW: burn-and-turn from ahead: a TSF flying backwards at the camera, guns on the herd | flipfront @ 7.40 s |
| 79 | 1:47.29 | 1:47.64 | THE DROP: chasing the wing weaving low through the herd (camera banking) | weavechase @ 10.40 s |
| 80 | 1:47.64 | 1:47.99 | NEW: from the seat: Q+D / A+E burn-and-turns, a Q+E spin, hard banked rolls, guns firing | bntfp @ 10.20 s |
| 81 | 1:47.99 | 1:48.68 | Type-79 cuts against Grapplers (AI ace) | bladeside @ 12.00 s |
| 82 | 1:48.68 | 1:49.37 | Destroyer-class line charging the camera | dfront @ 4.60 s |
| 83 | 1:49.37 | 1:50.07 | Whip orbit: a boost hop in the brawl | brwhip @ 9.40 s |
| 84 | 1:50.07 | 1:50.76 | From the seat: Type-79 drawn, under the Fort-class's legs | fortsword2 @ 1.70 s |
| 85 | 1:50.76 | 1:51.45 | Blades drawn on order | bladeorder @ 10.40 s |
| 86 | 1:51.45 | 1:52.15 | NEW: sword frenzy (RED ACE), low | frzlow @ 16.40 s |
| 87 | 1:52.15 | 1:52.84 | NEW: Shiden Flight (UN BLUE) burn-and-turns | flipsh @ 8.40 s |
| 88 | 1:52.84 | 1:53.54 | NEW: from the seat: both rifles firing on the boost | gunfp @ 4.60 s |
| 89 | 1:53.54 | 1:54.23 | Back to back: Kurenai's wing and the Royal Guard in a ring, firing outward | ringorbit @ 16.60 s |
| 90 | 1:54.23 | 1:54.58 | NEW: burn-and-turns and spins, broadside | flipside @ 1.60 s |
| 91 | 1:54.58 | 1:54.92 | NEW: from the seat: Q+D / A+E burn-and-turns, a Q+E spin, hard banked rolls, guns firing | bntfp @ 3.00 s |
| 92 | 1:54.92 | 1:55.27 | NEW: sword frenzy: an ACE with a Type-79 in each hand (whip orbit) | frzwhip @ 11.00 s |
| 93 | 1:55.27 | 1:55.62 | NEW: burn-and-turn: chasing the wing as they whip round 180 and fly backwards firing into the herd | flipchase @ 11.20 s |
| 94 | 1:55.62 | 1:58.39 | Low under a weaving TSF over the herd | weavelow @ 11.00 s |
| 95 | 1:58.39 | 2:01.89 | THE DEATH: from the seat mid-fight, guns firing, then the Laser-class beam | midfight @ 0.25 s |
| 96 | 2:01.89 | 2:19.84 | Black: 3.0 s of true silence; NDIV-2 flares in, NEVER / DIE / IN / VAIN on its beats, the key art (title painted in) slams in on its hit (2:07.53), the fan-game lines | assets/ui/title_bg.png |

Foreground radio (subtitled, same times as v7): "Dinner's on me tonight. All of us, together!" 0:09.0; 01 "All units, on me. Low and fast..." 0:28.4; "Laser-class! All units, get down!" 0:47.4; Capt. Kurenai "Here they come! All units, on me!" 1:09.9 (into the drop); the sergeant "Hold the line, you bastards!" 1:27.6; "They're through the wire! Fix bayonets!" 1:37.6; 02 "They're on me!" 1:48.6. Background: v7's 33 trailer radio lines, but the fleet's fire / salvo calls moved to 0:50.6 / 0:55.0 (with the guns) and the AWACS Grappler and Destroyer calls to 1:21.4 / 1:23.4.
