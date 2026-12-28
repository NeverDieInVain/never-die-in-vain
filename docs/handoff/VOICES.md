# Voices (ElevenLabs)

Who speaks with which ElevenLabs voice, and what you can do with those voices from another account.

You only need this to record **new** lines. Everything already recorded is in the asset zips (`audio/`), and the game plays it without an ElevenLabs account.

## The three kinds
| Kind | What it is | From another account |
|---|---|---|
| Designed | Made for this game with Voice Design, from a written description | Not by ID alone: see "Can another account use them?" |
| Library | Another person's voice, from ElevenLabs' public Voice Library | Yes, while its owner still shares it: see "Adding a library voice" |
| ElevenLabs default | One of ElevenLabs' own voices | Look for it by name or ID; ElevenLabs can retire these |

## The wing's 16 pilots
All 16 are Designed.

| Key | Name on ElevenLabs | Character | Voice ID | Player can pick it |
|---|---|---|---|---|
| `tsf_m1` | Japanese Male TSF Pilot 1 | Young anime protagonist | `oeW8QXYVFgY9U2pu4281` | Yes |
| `tsf_m2` | Japanese Male TSF Pilot 2 | Older veteran, steady | `uWzoWo6qcYDspZ7IX8Jo` | Yes |
| `tsf_m3` | Japanese Male TSF Pilot 3 | Cocky hotshot | `y4svzClhzUybjr3l9SuK` | |
| `tsf_m4` | Japanese Male TSF Pilot 4 | Moody lone wolf | `enZlUQQpQDaRLXJDkEzr` | Yes |
| `tsf_m5` | Japanese Male TSF Pilot 5 | Old grizzled veteran | `XwefzmnbGUtBfhGSXXzj` | |
| `tsf_m6` | Japanese Male TSF Pilot 6 | Larger-than-life hero | `Sefr2dtrMQiYmgsxtWsu` | Yes |
| `tsf_m7` | Japanese Male TSF Pilot 7 | Shy rookie | `c3Bt1gBAi085ZdlIM0Tg` | |
| `tsf_m8` | Japanese Male TSF Pilot 8 | Cold strategist | `MkVUHq7GCNC5aVPTLmrl` | |
| `tsf_f1` | Japanese Female TSF Pilot 1 | Tomboy ace | `9YsyqQx5zoEFhq83Sban` | Yes |
| `tsf_f2` | Japanese Female TSF Pilot 2 | Ice-queen elite | `YYZhcUmJjYmI2hhmQTWN` | Yes |
| `tsf_f3` | Japanese Female TSF Pilot 3 | Bubbly rookie | `ZDJLhimxzswM9TgqvUqC` | |
| `tsf_f4` | Japanese Female TSF Pilot 4 | Gentle older sister | `qYtm4GxEJzudxdpTYdNv` | |
| `tsf_f5` | Japanese Female TSF Pilot 5 | Commanding senior | `E89SHQWm9XnLbmtsxGAC` | |
| `tsf_f6` | Japanese Female TSF Pilot 6 | Warm big sister | `tNsTzZClNRJASYKTHyjC` | |
| `tsf_f7` | Japanese Female TSF Pilot 7 | Stern senior officer | `YERkhZS0S16O0SCy9q1X` | |
| `tsf_f8` | Japanese Female TSF Pilot 8 | Tsundere rookie | `WaIXrerMbKM4KIad4FSN` | Yes |

All are recorded with the model `eleven_v4`, stability 0.5, similarity 0.75. New pilots draw only from these 16.

## Everyone else
`Code` is the speaker's key in `data/voice_sheets.json`, which also has each voice's settings and a description of the character. Some voices play more than one part.

### Story characters
| Who | Code | Voice's name on the author's account | Voice ID | Kind | Model |
|---|---|---|---|---|---|
| Capt. Kurenai | `KU` | Kurenai 1 | `jJH9j1J5pEC0SFXDPiIE` | Designed | v4 |
| Col. Kuze | `HQ` | Kuze (Masafumi) | `nkmkwBCNHgzLGGnbmMTD` | Library | v3 |
| Capt. Yashiro | `YA` | Yashiro (Kinako) | `t3iNwCjYhE9IEQPVBlys` | Library | v3 |
| Kagari (Zero-1) | `01` | Bella - Professional, Bright, Warm | `hpp4J3VqNfWAUOO0d1Us` | ElevenLabs default | v3 |
| Tsukikage (Zero-2) | `02` | Jessica - Playful, Bright, Warm | `cgSgspJ2msm6clMCkdW9` | ElevenLabs default | v3 |
| Hayabusa (Zero-3) | `03` | Laura - Enthusiast, Quirky Attitude | `FGY2WhTYpPnrIDTdsKH5` | ElevenLabs default | v3 |
| 1st Lt. Tachibana (Hotaru-1) | `S1` | Claude Actors - Tachibana, Hotaru-1 (hoarse alto, 25-29) | `xjyeWn7O1uDRE03UrL6B` | Designed | v4 |
| Morishita (Hotaru Flight) | `S2` | Morishita (Kurea) | `IgiTcMDSHJPIJjnlwIdM` | Library | v3 |
| Ogata (Hotaru Flight) | `S3` | Ogata (Akira) | `DOL4zlUH4vnnX1hByxsw` | Library | v3 |
| 2nd Lt. Yuma Kirishima (Hotaru-4) | `ME_h4` | Pilot (Daisuke) | `ss9cJxDAEMXP4wfQ3GPr` | Library | v4 |
| Kurosawa (Hotaru-5) | `S5` | Kurosawa (Itsuki) | `oAlEJuW30knHWhA6cF0e` | Library | v3 |
| Iwasaki (Hotaru Flight) | `S6` | Iwasaki (Sora) | `4sirbXwrtRlmPV80MJkQ` | Library | v3 |
| Fujimura (Hotaru-7) | `S7` | Claude Actors - Fujimura, Hotaru-7 (soft low tenor, 21-24) | `falA96044myKdju8vr6X` | Designed | v4 |
| Asakura (Hotaru-8) | `S8` | Pilot (Kano) | `OSwaPSNdfituxkWcjlkR` | Library | v3 |
| Shirasagi (intro's second flight) | `C5` | Yashiro (Saori) | `ozfS3gQtjFX3kQyJ12dX` | Library | v3 |
| Kogarashi (intro's second flight) | `C6` | Hana (Irohauta) | `uYwU1hsbnP5viqq9qhob` | Library | v3 |
| Ibuki (intro's second flight) | `C7` | Morishita (Fumi) | `PmgfHCGeS5b7sH90BOOJ` | Library | v3 |
| Shigure (intro's second flight) | `C8` | Hana (Sumire) | `KtSs8OSniRPofXnr5PeA` | Library | v3 |

### CP and command
| Who | Code | Voice's name on the author's account | Voice ID | Kind | Model |
|---|---|---|---|---|---|
| CP, the command post | `CP` | Tachibana (Hiromi) | `NvhgGxXb4NEIE2LNSzzn` | Library | v4 |
| CP for the fleet, in OPERATION: BEACHHEAD | `CF` | Claude Actors - BEACHHEAD Fleet CP (woman, late 30s) | `EcqwfdOHasIiUZHgwSmw` | Designed | v4 |
| Maj. Gen. Arima | `GN` | Claude Actors - Maj. Gen. Arima (cold, 60) | `mukzM9iWr9Za6EKgGRHo` | Designed | v4 |
| Maj. Oba | `OB` | Army (Oba) | `6Cyx0XEbPwpq13lUgQgx` | Designed | v3 |
| Duty officer | `BD` | Army (Kanda) | `WtQcUJZg3r6msSWEHK9w` | Designed | v3 |
| Evacuation control | `EV` | Claude Actors - SEAWALL Evac Control (warm alto, 40s) | `D7DlNc07P3n4UHcoa4by` | Designed | v4 |
| THE SEAWALL's evacuation control | `SWE` | Claude Actors - SEAWALL Evac Control (warm alto, 40s) | `D7DlNc07P3n4UHcoa4by` | Designed | v4 |
| THE SEAWALL's wall commander | `SWA` | Claude Actors - SEAWALL Wall Commander (gravel, 50s) | `QeHH7YpFcQz2GBbczQiB` | Designed | v4 |
| Carrier captain | `SC` | Claude Actors - Carrier Captain (deep, 50s) | `rgWjnV24AzeiTEnNmw3j` | Designed | v4 |

### The player's older voices
| Who | Code | Voice's name on the author's account | Voice ID | Kind | Model |
|---|---|---|---|---|---|
| Bright | `ME_bright` | Alice - Clear, Engaging Educator | `Xb7hH8MSUJpSbSDYk0k2` | ElevenLabs default | v3 |
| Cool | `ME_cool` | Sarah - Mature, Reassuring, Confident | `EXAVITQu4vr4xnSDxMaL` | ElevenLabs default | v3 |
| Hero | `ME_hero` | Liam - Energetic, Social Media Creator | `TX3LPaxmHKxFdv7VOQHJ` | ElevenLabs default | v3 |
| Deep | `ME_deep` | Player (Deep) | `95NP5WAWa518qx0bZr0k` | Designed | v3 |

### Other flights and radio speakers
| Who | Code | Voice's name on the author's account | Voice ID | Kind | Model |
|---|---|---|---|---|---|
| 3rd Mechanised, commander | `AR1` | Army (Ryusei) | `rRab5jkpRHptfg9j6YQ6` | Library | v3 |
| Nakamura Line | `LN` | Army (Ryusei) | `rRab5jkpRHptfg9j6YQ6` | Library | v4 |
| Hill 512 | `PT` | Army (Ryu) | `D3L9PtKnIVJXdgK444Ey` | Library | v4 |
| FARP Kamiyama | `FP` | Army (Ryu) | `D3L9PtKnIVJXdgK444Ey` | Library | v4 |
| Artillery | `FD` | Army (Takamasa) | `xeuGp5e7xzV9lMbAK8Vd` | Library | v4 |
| 3rd Mechanised, NCO | `AR2` | Army (Ryu) | `D3L9PtKnIVJXdgK444Ey` | Library | v3 |
| Ground Unit | `GU` | Army (Ryusei) | `rRab5jkpRHptfg9j6YQ6` | Library | v4 |
| Valkyrie-1 | `V1` | Tachibana (Hiromi) | `NvhgGxXb4NEIE2LNSzzn` | Library | v3 |
| Kiji-1 | `K1` | Kuze (Akio) | `eRD4wLHoHH7P30TZIexm` | Library | v3 |
| Kiji-2 | `K2` | Kuze (Shohei) | `hBikSXerFyZoO9gph3x2` | Library | v3 |
| Sector 3 | `AS` | Army (Kanda) | `WtQcUJZg3r6msSWEHK9w` | Designed | v3 |
| Outpost 2 | `AT` | Army (Takamasa) | `xeuGp5e7xzV9lMbAK8Vd` | Library | v3 |
| Kamiyama Depot | `DP` | Army (Hirano) | `FeGSgNt15wQKVBgyizrY` | Designed | v3 |
| Honour Guard | `SG` | Army (Oba) | `6Cyx0XEbPwpq13lUgQgx` | Designed | v3 |
| Army net 1 | `N1` | Tonatsu-Japanese Deep & Calm Male | `ft4S7uJtotXoBiXBLkzh` | Library | v4 |
| Army net 2 | `N2` | Tonatsu-Japanese Deep & Calm Male | `ft4S7uJtotXoBiXBLkzh` | Library | v4 |
| Army net 3 | `N3` | SAMURAI – Japanese Natural Male Voice | `TlxVR97quVHvTxE8Qkcm` | Library | v4 |
| Army net 4 | `N4` | SAMURAI – Japanese Natural Male Voice | `TlxVR97quVHvTxE8Qkcm` | Library | v4 |
| Army net, radio operator | `NF1` | Army (Aoi) | `0U7TleXDj8q9bLmJti5f` | Designed | v4 |
| Army net, young private | `NF2` | Army (Haruna) | `Q6JAQyOzaDa2TkJqlCQJ` | Designed | v4 |
| HALBERD-1 (the orbital divers' lead) | `OD` | Claude Actors - HALBERD-1 (macho Texan, 40s) | `AWE3RsmP8a6PnRDdiWsB` | Designed | v4 |
| Army net, company commander | `NF3` | Army (Saeko) | `E284HYPHRp9meYWMzOcv` | Designed | v4 |
| Fleet net, flagship operations officer | `NV1` | Fleet (Rinko) | `RV1uDnbCHB5DpQ4jhhkK` | Designed | v4 |
| Fleet net, carrier deck control | `NV2` | Fleet (Mio) | `Biwvag41gDDNyBfc4BAM` | Designed | v4 |
| Fleet net, landing-craft control | `NV3` | Fleet (Kyoko) | `Ktyc77N4cqKR3Bvc344W` | Designed | v4 |
| Fleet net, destroyer captain | `NV4` | Claude Actors - Destroyer Captain (gravel, 60) | `82WwgrKaQzfLi1IzDPZj` | Designed | v4 |
| Fleet net, carrier air boss | `NV5` | Fleet (Tsuda) | `SiBpaauhVulf7GP47KY0` | Designed | v4 |
| Fleet net, Wadatsumi operations officer | `NV6` | Fleet (Isao) | `15WTWmZnLSkfEedYxWyM` | Designed | v4 |
| Armour | `AO` | Army (PapaJi) | `rDiGqdvxRVKhplqZE31x` | Library | v3 |
| Convoy driver | `DR` | Driver (Kansai) | `sBIa3gosnsnWSI4BWdvV` | Designed | v4 |
| Civilian 1 | `CV1` | Pilot (Seya) | `ugYcuAusTuWCSOpJD0Xd` | Library | v3 |
| Civilian 2 | `CV2` | Kuze (Jun) | `JOcmGzB8OFjY8MhjHHEf` | Library | v3 |
| Strike Lead | `BL` | Army (Oba) | `6Cyx0XEbPwpq13lUgQgx` | Designed | v4 |
| Civilian 3 | `CV3` | Army (Ted) | `mQmSkjtLuwHx9jREhSzd` | Library | v3 |
| Civilian 4 | `CV4` | Pilot (Kuon) | `B8gJV1IhpuegLxdpXFOE` | Library | v3 |
| Medic | `MD` | Army (Kanda) | `WtQcUJZg3r6msSWEHK9w` | Designed | v3 |
| Line Infantry | `PV` | Army (Goro) | `OixLI492Bx532sSKQRim` | Library | v3 |
| Prefectural Police | `PO` | Army (Shimura) | `3U6tYxUqUpcplL5Qep78` | Library | v3 |
| Observation Post | `AW` | Army (Ryusei) | `rRab5jkpRHptfg9j6YQ6` | Library | v3 |
| Supply Depot | `DE` | Army (Hirano) | `FeGSgNt15wQKVBgyizrY` | Designed | v3 |
| Convoy, a child | `KD` | Civilian (Koume) | `nvAEN8lxUT4UJcAyxcCQ` | Library | v3 |
| Convoy, a mother | `MO` | Tachibana (Satomi) | `wcs09USXSN5Bl7FXohVZ` | Library | v3 |
| Okuyama Line (company commander) | `FL1` | Army (Ryusei) | `rRab5jkpRHptfg9j6YQ6` | Library | v3 |
| Okuyama Line (young soldier) | `FL2` | Army (Takamasa) | `xeuGp5e7xzV9lMbAK8Vd` | Library | v3 |
| Wadatsumi-1 | `W1` | Japanese Female TSF Pilot 1 | `9YsyqQx5zoEFhq83Sban` | Designed | v4 |
| Shiden Flight 1 | `SH1` | Japanese Male TSF Pilot 4 | `enZlUQQpQDaRLXJDkEzr` | Designed | v4 |
| Shiden Flight 2 | `SH2` | Japanese Female TSF Pilot 3 | `ZDJLhimxzswM9TgqvUqC` | Designed | v4 |
| Shiden Flight 3 | `SH3` | Japanese Male TSF Pilot 7 | `c3Bt1gBAi085ZdlIM0Tg` | Designed | v4 |
| Wadatsumi pilot A | `WA` | Claude Actors - Wadatsumi Pilot A (buff, 30s) | `RkkiNLf8eqZ6BYK8mrdZ` | Designed | v4 |
| Wadatsumi pilot B | `WB` | Claude Actors - Wadatsumi Pilot B (buff, 40s) | `6Sj5XM1TOxlqD6mUx8OV` | Designed | v4 |
| A-10 pilot A | `TA` | Claude Actors - A-10 Pilot A (buff, 30s) | `dH7CaYeeJS75rZ7CshXK` | Designed | v4 |
| A-10 pilot B | `TB` | Claude Actors - A-10 Pilot B (buff, 40s) | `fm9857zkdz21YZxNFCaS` | Designed | v4 |
| Shiden Flight's lead, THE SEAWALL | `SD` | Claude Actors - SHIDEN Flight Lead (firm, 20s) | `JC0833DrjsULXI36R8Xn` | Designed | v4 |
| Unlisted Flight Leader (INTERCEPT) | `HX` | Claude Actors - INTERCEPT Rogue Leader (dry hoarse baritone, 40s) | `9TlxsDLHh8lw7EHnwuWI` | Designed | v4 |
| Crew Chief (CULLING OPERATION) | `FS` | Claude Actors - CULL Crew Chief (gravel, 50s) | `iukjNedy0ye6L3P1YcRh` | Designed | v4 |
| Firebase Hagane Radio Operator | `FB` | Claude Actors - Firebase Radio Operator (tense tenor, 20s) | `a0tzgPvMgnhrnfS9TWdx` | Designed | v4 |

### Cockpit and TV
| Who | Voice's name on the author's account | Voice ID | Kind |
|---|---|---|---|
| Cockpit system voice, Japanese (default) | River - Relaxed, Neutral, Informative | `SAz9YHcvj6GT2YYXdXww` | ElevenLabs default |
| Cockpit system voice, American | Claude Actors - TSF System Voice American (crisp cool mid, 30s) | `2RqaSlCECYkeREkvdqym` | Designed |
| Cockpit system voice, Russian | Claude Actors - TSF System Voice Russian (crisp cool mid, 30s) | `YktPORUUcj4uCP9lqRhg` | Designed |
| Cockpit system voice, German | Claude Actors - TSF System Voice German (crisp cool mid, 30s) | `IiPZsGm6qfnjWiZvR4ce` | Designed |
| Cockpit system voice, Chinese | Claude Actors - TSF System Voice Chinese (crisp cool mid, 30s) | `MkgcKYAs1oCeqQ6jiZ9K` | Designed |
| Reiko Hanamura, Teito News | Claude Actors - Teito News Anchor Hanamura (Japanese, clear warm mid, 30s) | `hhcHjgU6JqmNYT3kHqGh` | Designed |
| Clare Whitfield, BWS World News | Claude Actors - BWS Anchor Clare Whitfield (clear warm British mid, 30s) | `zptuAtbSUqIqq8ElZHOH` | Designed |
| Drill sergeant (not used yet) | Claude Actors - Drill sergeant (gruff gravel, 50s) | `axXkXhVpg61kbQ1q1XWk` | Designed |

### Lounge radio, Volk and townspeople
| Who | Voice's name on the author's account | Voice ID | Kind |
|---|---|---|---|
| May Day, host of the lounge radio's phone-in | Radio (Zoey) | `ROkSP7oeR0SRS2aHJXMo` | Library |
| Phone-in caller | Radio (Gerald) | `kWP9IFjxDUQBEVUpJcnm` | Designed |
| Phone-in caller, a mother | Radio (Mother) | `Lz2ZNRCELtOTtUyhOFRv` | Designed |
| Phone-in caller, a husband | Radio (Husband) | `HpYzLAl74Ae28CHOhg4Y` | Designed |
| Volk flight 1, commander | Volk Commander | `aJC9di73GYKqRpVCR663` | Library |
| Volk flight 2, sergeant | Volk Sergeant | `lS2dOWEY3p813guFg8oB` | Library |
| Volk flight 3 | Volk Three | `gRp20jh5cr1dR3Lhhapi` | Library |
| Volk flight 4, rookie | Volk Rookie | `g1G73EpCIdK4HUyDiLYF` | Library |
| REFUGEE EXTRACTION, military police | Town MP (Goda) | `oqOicxjDU0kIuAKcwIpQ` | Designed |
| REFUGEE EXTRACTION, military police | Town MP (Arima) | `f7o10AcUtf3zlVHybpkW` | Designed |
| REFUGEE EXTRACTION, military police | Town MP (Kiriko) | `uVzBEf7Lujojc2NBm4QK` | Designed |
| REFUGEE EXTRACTION, townsperson | Town (Haruka) | `QXZLB3zLUwz21OLvI2Bu` | Designed |
| REFUGEE EXTRACTION, townsperson | Town (Isamu) | `qpXnv8hPAniAmrdd3HPi` | Designed |
| REFUGEE EXTRACTION, townsperson | Town (Michiko) | `Ltb3IESQruBSV6ucHN29` | Designed |
| REFUGEE EXTRACTION, townsperson | Town (Shota) | `KybCU9tDKSoMYhXyFIZ7` | Designed |
| REFUGEE EXTRACTION, townsperson | Town (Tetsuji) | `v9szy6fXF6qtxTXaNwJ2` | Designed |
| REFUGEE EXTRACTION, townsperson | Town (Tome) | `DpkHKFc9yv7g9GeX9z1q` | Designed |

Not listed here: the radio phone-in's other callers, and voices that were tried or retired. [voices.md](../voices.md) has the casting history.

## Can another account use them?
**The designed voices: not by ID alone.** The author wants others to be able to use them. On 2026-12-28 none of the 16 pilot voices was shared, and [ElevenLabs' help page](https://elevenlabs.io/docs/help-center/product/voices/my-voices/how-do-i-share-a-voice) said that Voice Design voices can only be shared with members of the same workspace. It said they can't be put in the Voice Library or shared by link. Check that page again, as the rule may change.

| Way | What you get |
|---|---|
| The author adds you to their ElevenLabs workspace and shares the voices with you | The same voices and the same IDs, so nothing in the project changes |
| Design them again on your own account | Similar voices, not identical ones, with new IDs |
| Keep the recorded lines and don't add any | The original voices, as they are now |

### Designing them again
1. Set `ELEVENLABS_API_KEY`.
2. Take the voice's description and preview text from [VOICE_PROMPTING.md](../VOICE_PROMPTING.md), under "Designing a new voice". It has the 16 pilots. For other designed voices, look in [voices.md](../voices.md); not every description was kept in full.
3. Run `node tools/voice/design.mjs preview <folder> "<description>" "<preview text>"` and listen to the previews.
4. Save the best one: `node tools/voice/design.mjs save <folder> <n> "<name>" "<description>"`.
5. Replace the old ID with the new one in `data/pilot_pool.json`, `data/voice_sheets.json` and `data/radio_lines.json`.

A redesigned voice won't match lines already recorded with the old one. Either record that pilot's whole set again (`node tools/voice/pilotgen.mjs plan` shows its size, and recording costs credits), or give the new voice its own key.

### Adding a library voice
`node tools/voice/add_shared_voice.mjs <public_owner_id> <voice_id> "<name>"` adds a shared voice to your account. Give it exactly the name below, because the tools look most of these up by name. It fails if the owner has stopped sharing the voice; then pick another voice and record that character again. Each library voice has its owner's terms, so read them on ElevenLabs first.

| Voice | Voice ID | Public owner ID |
|---|---|---|
| Army (Goro) | `OixLI492Bx532sSKQRim` | `942aa316c536f112fc2a0cb845f6701a4732563412eb593f6e397c14e4f157d9` |
| Army (PapaJi) | `rDiGqdvxRVKhplqZE31x` | `fb5296d46a058e1b18839f33a6d7600a4c4a24e6a57841460a31b50d467712b1` |
| Army (Ryu) | `D3L9PtKnIVJXdgK444Ey` | `68eb0b868d371816a4984ed8249c78c07978a0bc5334910da79a2a4e94ebc550` |
| Army (Ryusei) | `rRab5jkpRHptfg9j6YQ6` | `232abcbe75cc8513b7cf882a232aa09d25a7af7d0b9b39c8277b2784e78b32f6` |
| Army (Shimura) | `3U6tYxUqUpcplL5Qep78` | `4c801e77fca557b74c6861720dd76c8c386ce347b9cf0dbfeda366e76ed588d2` |
| Army (Takamasa) | `xeuGp5e7xzV9lMbAK8Vd` | `2ff77b5b42cd068675a6bbc9a338dd2ee1257dc80f0df3501d5700e17f7fb59b` |
| Army (Ted) | `mQmSkjtLuwHx9jREhSzd` | `c90fff6e4f7a89282694ddfbce921a63ed8b2aa54119e422646158172cf8ef36` |
| Civilian (Koume) | `nvAEN8lxUT4UJcAyxcCQ` | `3dc06ee9c5e83a2877910ffb3e81b06f5f4250cf18c322b4629f7cbc72c7e17a` |
| Hana (Irohauta) | `uYwU1hsbnP5viqq9qhob` | `95d38d0e1cd721340c3bac34357bb5ec9a9d38ef75028ff3c4ecb458d417c98a` |
| Hana (Sumire) | `KtSs8OSniRPofXnr5PeA` | `aa8d2544374994229d8b62e08f485af04257891d91d565d659dbb1c751efd04a` |
| Iwasaki (Sora) | `4sirbXwrtRlmPV80MJkQ` | `f254239e6a52345d0f3dd9750085f0ebb578d9871890697342a78235f8813457` |
| Kurosawa (Itsuki) | `oAlEJuW30knHWhA6cF0e` | `6221c9cafa493ba4de812402a3345574d1b6171315e1ba7c4ff08f4fda16b258` |
| Kuze (Akio) | `eRD4wLHoHH7P30TZIexm` | `8fb83fc2c0e2576b16d73321937df3551baf150441a27cafae3a8db8f723c1c1` |
| Kuze (Jun) | `JOcmGzB8OFjY8MhjHHEf` | `6798ba9ada523d37d10748ea42e9c0a8a9455bee37adc8dae9e80386bd255d6f` |
| Kuze (Masafumi) | `nkmkwBCNHgzLGGnbmMTD` | `6c1e6765e25066a4bb66e5201ff331c262c5fd21324095dcb50c5d6915ac2849` |
| Kuze (Shohei) | `hBikSXerFyZoO9gph3x2` | `eda38e0b17e42420ec9f015ffccbe1293a48fbc06c14573c849c7587caa36716` |
| Morishita (Fumi) | `PmgfHCGeS5b7sH90BOOJ` | `4b730ebd4f0d94fd79c8114493b066d52b525718deaa844038f12075911f3831` |
| Morishita (Kurea) | `IgiTcMDSHJPIJjnlwIdM` | `921c38de7eff56b64612502fe338cf8fc66bb576ef3ede1baad639abf17c84fc` |
| Ogata (Akira) | `DOL4zlUH4vnnX1hByxsw` | `92a7f5efc2990f53400b0ca769286cfc7d70202106476123e15b1202bf9a3747` |
| Pilot (Daisuke) | `ss9cJxDAEMXP4wfQ3GPr` | `cace9dad59ee249d59bf44b28430538519e8eacd08d9a320fa61614a7cbaa030` |
| Pilot (Kano) | `OSwaPSNdfituxkWcjlkR` | `e60b06ae3e8a6c84624dfc26bc0eb39ea705d1dd938536bb7552727facf2904e` |
| Pilot (Kuon) | `B8gJV1IhpuegLxdpXFOE` | `326987a0e96b328a15b0056915f06c20364d346e868deb24761e6453bb0c5f75` |
| Pilot (Seya) | `ugYcuAusTuWCSOpJD0Xd` | `2021c51ef905fb863c4c0291a8e169cfefcfd25c9da5487d1b8f50ddf9731cca` |
| SAMURAI – Japanese Natural Male Voice | `TlxVR97quVHvTxE8Qkcm` | `5885b0d4fe065d2eea01c95efb31cb6ef3adc160da4d01f9024f4ff96462b25b` |
| Tachibana (Hiromi) | `NvhgGxXb4NEIE2LNSzzn` | `c1f16853a7a051c40da1739e9f73cbceb0ff39545bd323c0a8ab7f40ef8d744c` |
| Tachibana (Satomi) | `wcs09USXSN5Bl7FXohVZ` | `f115cf5199bbf4945a84269a5f92f49df26b06d0c7f76472776480e7e6bb6cee` |
| Tonatsu-Japanese Deep & Calm Male | `ft4S7uJtotXoBiXBLkzh` | `ca83a4cb2421b0dd6f3e754a273119a845ee48bfd5d99b7816ef25bd4333c789` |
| Yashiro (Kinako) | `t3iNwCjYhE9IEQPVBlys` | `cef4f34d1ac633887ad5e2d6b366846b7862bc4c629aea9aa66af5eda6e72081` |
| Yashiro (Saori) | `ozfS3gQtjFX3kQyJ12dX` | `b4f589411e53b88985aa091d63dfbd1f7f9a4378fb86ceb9b2f924a0d40d637c` |
| Radio (Zoey) | `ROkSP7oeR0SRS2aHJXMo` | `e33eb547f8af39719b57253a6230915455d19c17d3f7781cabe273337a2e5df2` |
| Volk Commander | `aJC9di73GYKqRpVCR663` | `f4a5ff41a42c7b0bec32c38d60fdfbd8cff626d1972d015411cdfe0ac3ab7991` |
| Volk Sergeant | `lS2dOWEY3p813guFg8oB` | `041472d2b67932fdaec9d4bb6ad6a9f8e4f41ec29d0dabf0cc534cd5f7879035` |
| Volk Three | `gRp20jh5cr1dR3Lhhapi` | `9fa361014598fdbb240304952b950dc6d752933cd711916c66ad4e505d914c81` |
| Volk Rookie | `g1G73EpCIdK4HUyDiLYF` | `0eabac8faaa9bda174bdfc68458950267caf25a5b5daf5151fd1a2c8df1d7a38` |

If the designed voices are ever shared, the same command adds them. It prints the voice's ID on your account: if that differs from the ID here, change it in the three files above.
