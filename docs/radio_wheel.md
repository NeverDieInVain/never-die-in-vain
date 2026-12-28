# Radio wheel (built 2026-10-22)

The Developer's request: "pressing 6 brings up a radio hotwheel. First choice is who you are talking to (6 - 1 is 'Taka 1, Taka 6. Bla bla') or you can address the whole flight, with the various generic bark options."

## Using it
- **6** opens the wheel. 6 was free in missions; the debug scenes' camera keys don't run in a mission.
- **WHO.** 0 or your own number = the whole flight ("Taka, this is Taka-4."; Taka-4 pressing 6-4, the Developer 2026-10-22). 1-n = that flight slot ("Taka-1, this is Taka-4."). Dead or empty slots are greyed out. 9 = CP ("CP, this is Taka-4."), on any mission with a CP on the net.
- **WHAT.** These use 1-5 and 7-9. 6 is the wheel's own key and always closes it. The table is the flight's and the slots' ring; CP's is the COMMAND set below (procedural calls only).

  | Key | Category | Kind |
  |---|---|---|
  | 1 | CATCHPHRASE | call |
  | 2 | BATTLE CRY | open channel |
  | 3 | RAGE | open channel (screams) |
  | 4 | THANKS / NICE KILL | call |
  | 5 | COVERING YOU | call |
  | 7 | I'M HIT | call |
  | 8 | STEADY / HOLD TOGETHER | call |
  | 9 | GRIEF | open channel |

- **DANCE** (2026-12-23). 6, then - (minus), then 1-4 (Bubble, Pop, Funny, Bass Beats: the base's four), 0 STOP while dancing. Your TSF dances until it moves, leaves the ground, fires, draws the sword, raises the shield or falls. It needs both legs. The others in the flight see it. `scripts/tsf_dance.gd`; test `--tsf-dance-test[=<shots dir>]`.
- **Closing.** 6 or Esc closes the wheel. It also closes itself after 6 s untouched.
- **Mouse.** With the cursor free, hover and click. With the mouse captured, the mouse wheel moves the highlight and the middle button picks.
- **The game never pauses.** You fly on while the wheel is open. While it's open, the number keys go to the wheel (not the safeties, the fire selector or weapons order). 5 picked on the wheel is never read as the sword's 5 (`RadioWheel.eat_five`).
- **Controller** (2026-12-23). Hold the quick menu's button (A) for the wheel, or give it a button of its own (SETTINGS > CONTROLLER). The aiming stick points at a choice, or the D-pad steps round; A picks, B goes back a ring, then closes. The stick doesn't aim while the wheel is up. Test: `--pad-test`.

## The lines (data/radio_lines_wheel.json)
The `categories` list sets the order, the keys, each category's lines and the wingmates' reply categories. `lines` uses the radio's usual line format.

- **Calls** (`to` + `body: gen`, intensity urgent). These are the radio's own assembled calls (`Radio._assemble`): the to-clip + the from-clip + the body, all in your pilot voice.
  - The wheel sets the addressee: "flight" or "slot:N".
  - Every player voice already has urgent to-clips for every slot and every flight's bare name.
- **Open channel** (battle cry, rage, grief). These are full takes with no callsign, like every scream.
- **Script.** Written for urgent, high-stress combat delivery, then given a GPT human-speech pass on 2026-10-22. It's gender-neutral (no 俺 / 私), because every player voice says it.

| Category | Lines (EN subtitle) |
|---|---|
| CATCHPHRASE | Leave it to me! You can ALWAYS count on me! / Nobody dies today! NOBODY! / Don't worry about me! I'm still in this! |
| BATTLE CRY | Come get some! I'll take you ALL on!! / Here we GO! Crush every last one!! / Come on, monsters! You're NOT getting through!! |
| RAGE | RAAAAAGH!! DAMN YOU!! / AAARGH! I'll crush every last one!! / GAAAAAAAAH!! |
| THANKS | That saved me! I owe you one! / Nice shot! That saved me! |
| COVERING | Covering you! Go, now! / I've got your back! Eyes front! |
| I'M HIT | Ngh... I'm hit! Still moving! / Armour breached! I can't take much more! |
| STEADY | Steady! Hold the formation! / Stay close! We're ALL getting home! |
| GRIEF | Damn it...! I'll make them pay! / Why...?! Damn it— this isn't over! |

The same variant never plays twice running.

## Recording (every player voice: bright / cool / hero / deep, plus the FIREFLIES persona h4)
- **Bodies.** `node tools/voice/callsigns.mjs bodies --prefix me_rw_` (4 voices x 11 calls). A body's per-voice re-roll is `"salts": {"<voice>": "N"}` (callsigns.mjs reads it now, as lines.mjs does).
- **Free-form takes.** `node tools/voice/lines.mjs --prefix me_rw_` (4 voices x 8 lines).
- **Persona h4.** `node tools/voice/lines.mjs --persona h4 --prefix me_rw_` (19 full takes). It has no callsign clips, so the game plays the full take.
- **QC.**
  - Use `node tools/voice/clip_qc.mjs --context "..." me_rw_<line>_<voice> ...` (Gemini, one clip each). clip_qc now finds an ME call's body in `audio/radio/body/`.
  - The drift check against `data/voice_sheets.json` runs during recording.
  - Re-roll a reject with `--force --salt N`, then store the kept salt in the line's `salts`.
  - **Result (2026-10-22).**
    - The 4 player voices: 75/76 PASS. The first pass rejected 26, mostly Alice (bright) and Sarah (cool) reading flat; 4-14 salts each fixed all but one. The I'M HIT tags were strengthened and every voice re-recorded.
    - h4: 14/19 PASS.
    - The takes that never passed are a line's `skip`: me_rw_cry_a for bright; catch_b, cry_c, rage_b, hit_a and grief_a for h4. The wheel leaves them out for that voice, and every category still has a passing line in every voice.
    - Gemini's scores run generous, so listen to a few before trusting them.
- **Adding a line.** Add it to `lines` and to a category's `lines`, then run the commands above. Reserved story voices are never player voices: skip them.
- **Loading.** At mission start, every clip your voice can use loads in the background. That includes each human wingmate's voice, from their lounge look.

## On the air
- **Priority.** A bark never steps on a story line, CP, an order or a call. It waits for the air (10 s: a person said it), then it's dropped. Your own dropped bark toasts NET BUSY.
- **Calls.** These are radio calls (`Radio.CALLS`), so they're never heard over the top of anything.
- **Anti-spam.** You can't key a new bark while your last one is still waiting or on the air. After that there's a 4 s cooldown, and at most 3 barks in 25 s.
- **Refused nets.** The wheel won't open in a story's narrowed net (`story_only`), a crisis, mourning or the simulator.

## 6 > CP: THE COMMAND SET (procedural calls only, 2026-10-26)
The Developer: "mod the radio wheel so any calls to command contain just instruction stuff, no grief barks etc, like 'I'm out of ammo/fuel, requesting withdrawal', 'my squad all got killed, requesting withdrawal'".

- **What shows.** WHO = 9 (CP) offers only the categories marked `cp_only` in data/radio_lines_wheel.json, and each only while its condition holds (`RadioWheel.cmd_ok`). The flight and the slots never see them, and CP never sees a battle cry, rage, grief or any other open-channel bark. With nothing that fits, the ring shows one greyed NOTHING TO SEND.
- **The calls.** Each is an assembled call ("CP, this is Taka-4." + the body) in every player voice; h4 has full takes.

  | Key | Call | Shown while | Line (EN subtitle) |
  |---|---|---|---|
  | 0 | REQUEST SUPPLY | the emergency salvo is there (below) | Requesting supply rounds! Fire them on my position! |
  | 1 | WITHDRAWAL - OUT OF AMMO | my rifles at or under 8 % of the load (`WD_DRY`, StorySortie's own count), and the flight in a stage it can be withdrawn from | I'm out of ammunition. Requesting permission to withdraw. |
  | 2 | WITHDRAWAL - BINGO FUEL | my tank at the sortie's bingo, the same stage rule | I've only got enough propellant left to get home. Requesting permission to withdraw. |
  | 5 | WITHDRAWAL - BATTLE DAMAGE | a jump unit gone, both legs gone or the torso under 30%, the same stage rule, and no order home standing (5 is NEGATIVE then); granted as BINGO FUEL is | My machine can't take any more. Requesting permission to withdraw. |
  | 9 | SUPPORT CARRY | a withdrawal called or ordered first, then my tank at the sortie's joker or critical damage: docs/support_carry.md | I can't make it back on my own. Requesting a support carry. |
  | 3 | WITHDRAWAL - FLIGHT LOST | every other machine of my flight dead or out of its machine, the same stage rule | The rest of my flight is down, and I'm the only one left. Requesting permission to withdraw. |
  | 4 | REQUEST SUPPORT - UNDER HEAVY ATTACK | 12+ BETA within 500 m, or BETA on the hull; again after 60 s | I'm under heavy attack. Requesting support at my position. / There are too many of them, and I'm about to be overrun. Requesting immediate support. |
  | 7 | REPORT - OBJECTIVE DONE | LASERJAGD's Laser-class objective done (`hunt_done`), once a sortie | Objective complete. The Laser-class are confirmed destroyed. |
  | 8 | REPORT - HEAVY DAMAGE | a main part under 50 %, or the torso under 65 %; again after 90 s | Legs on: I've taken heavy damage, but I'm still combat effective. Both legs gone: Both my legs are gone! I can't set down, and I'm not combat effective anymore! Both gone and propellant at joker or under: I've lost both legs and I'm almost out of propellant! I can't fight like this. I need recovery! (a line's `need`, `RadioWheel._fits`; the bug note 2026-11-01) |

  "A stage it can be withdrawn from" is StorySortie's own rule for the bingo / winchester withdrawal: a stage before the exit with the hunt not done, or a supply watch; not already withdrawn, recalled or ending.
- **CP's answer.** It comes after the call is out plus a human beat (0.8-1.4 s, the AI-reacts-after-radio rule), from the host (or solo): `RadioWheel._cp_answer`.
  - **Withdrawal granted** when nothing below refuses it. It goes down the flight lead's own O / 0 call's path, `StorySortie.withdraw(<why>, true)`: CP's `st_sj_cp_ack_rtb` ("Copy, withdrawal approved. Come on home."), the hunt aborted into `rtb_abort` (before the exit) or the supply watch recalled, the whole flight on its way home. The flight flies the RTB route, whose points are in the mission's AO (docs/misconduct.md), so it's a permitted withdrawal, never desertion. The debrief's reason says so: FAILURE - WITHDRAWN - WITHDRAWAL APPROVED BY CP: OUT OF AMMUNITION / BINGO FUEL / FLIGHT LOST (`StorySortie.cp_permit`, `objective_reason`).
  - **Refused, support coming** (`st_sj_cp_rw_deny`: "Negative, hold your position. Support is on its way to you."): only when support really is coming. For OUT OF AMMO that's a relief flight not yet on station (scripts/relief_flight.gd) or supply to rearm from (`Resupply.can_rearm`: a convoy rolling or open, a drop coming or down). For FLIGHT LOST it's only a relief flight (supply brings no wingmates). BINGO is never refused for support: bingo is the flight's way home.
  - **Refused, the hold's last seconds** (`st_sj_cp_rw_final`: "Negative, it's almost over. Hold out a little longer."): a timed hold with under 20 s left (`FINAL_S`).
  - **Refused, the flight still loaded** (`st_sj_cp_rw_stay`, OUT OF AMMO only): StorySortie's OTHERS_LOAD rule. One pilot dry isn't the flight dry while another has a real load.
  - **The last-man relief** (docs/relief_flight.md) isn't built, so nothing new is sent: FLIGHT LOST is refused only while a relief that's already scheduled is really coming, and otherwise granted. No relief is ever promised that doesn't come.
  - **Support:** what's really coming. A relief flight on its way: `st_sj_cp_relief_<minutes>` ("A relief flight is on its way, a minute out..."). Supply: `st_sj_cp_rw_sup` ("Copy, support is on its way to you. Hold out until it gets there."). Nothing: `st_sj_cp_relief_none` ("There's no relief to send, because every flight is out. Hold on for as long as you can.").
  - **Reports:** an acknowledgement only: `st_sj_cp_rw_done` ("Copy, Laser-class destruction confirmed. Good work.") and `st_sj_cp_rw_dmg` ("Copy. Don't push it, and report in the moment the situation changes."). The no-legs reports get their own (the call's line's `cp`): `st_sj_cp_rw_dmg_legs` ("Copy, you're out of the fight. Keep your altitude, stay with your flight, and don't set down.") and `st_sj_cp_rw_dmg_dry` ("...Don't waste a drop of propellant, stay with your flight, and don't set down out there."). No recovery is promised.
  - A call to the requester alone (`"to": "player"`: the denials, support, the reports) plays only on their machine. The grant is the flight's, so everyone hears it.
- **THE BARK CONTEXT.** Every pilot call has a rule in data/bark_context.json. The new need `cmd <name>` asks `RadioWheel.cmd_ok` for the speaker (another human is speaker `H<slot>`; BarkContext.body_of finds their machine). REQUEST SUPPORT needs 4+ BETA within 800 m. So the audit FAILS a withdrawal call aired when the pilot wasn't dry, at bingo or alone.
- **Lines.**
  - Bodies: `node tools/voice/callsigns.mjs bodies --prefix me_rw_cp_` (4 voices x 7) and CP's `--prefix st_sj_cp_rw_` (6, in data/radio_lines_sortie.json).
  - h4: `node tools/voice/lines.mjs --persona h4 --prefix me_rw_cp_` (7 full takes).
  - Script: GPT human-speech pass 2026-10-26.
  - QC (clip_qc, 2026-10-26): 36 of 41 takes passed first time. The 5 rejects (h4 winchester and bingo, deep bingo and support_b, cool lost) passed on salt 1, kept in `salts`.
- **Wire.** NET_PROTOCOL 83. The calls are new `rw` categories; the host's answer goes back as `rw` `{k: "cp", id, s, all, p}` (`p`: the permitted withdrawal's reason, for the client's debrief).

## 6 > CP > REQUEST SUPPLY (merged with the LASERJAGD round's emergency supply, be906018)
- **What it is.** LASERJAGD's one-a-sortie emergency supply salvo used to have key 6 to itself. It now lives in the wheel: 6, 9 (CP), 0 (REQUEST SUPPLY).
- **When it shows.** The item appears under CP only while `Resupply.request_available()` says the salvo is there: the mission's guns, `min_t` passed, not used, none on the way. A client sees it whenever the mission has guns; the host answers with CP's "none left" if the salvo's gone.
- **What happens.**
  1. The pilot's own call goes out: me_rw_supply_a / _b, e.g. "CP, this is Taka-4. Requesting supply rounds! Fire them on my position!"
  2. Once it's out (its length + 0.3 s), the wheel calls Resupply's own entry point, `request_input()`. Its rules and limits are untouched: the host decides, and a client sends `rs_req`.
  3. CP answers after the call ("Supply rounds in forty seconds!").
  4. A call that never gets on the air still sends the request: it's an emergency.
- **Where it's listed.** The direct key-6 binding in resupply.gd is gone. The running-dry hint reads "6 > CP > SUPPLY", and the F1 card lists it.

## 6 > ALL > 0 KILL ORDER (the kill doctrine, 2026-10-26)
- **What it is.** When you lead the flight (`StorySortie.sl()` names you) into a Laser-class kill, you pick how the flight
  goes in: **1 STRIKE** (NOE runs over the herd) or **2 GRIND** (push in from a stand-off). See docs/laserjagd_v2.md
  "THE KILL DOCTRINE" and scripts/kill_doctrine.gd.
- **When it shows.** Under ALL (0, or your own number) as item 0 KILL ORDER, only while the kill's doctrine is still
  to be picked (`Story.kd_pick_open`). The HUD prompt says so: "KILL ORDER: 6 > 0 > 0, THEN 1 STRIKE / 2 GRIND". It
  opens a third ring with the two orders (categories with an `"order"` in data/radio_lines_wheel.json; they never show
  on the normal WHAT ring).
- **What happens.** Your call goes out (me_rw_strike_a / _b, me_rw_grind_a / _b: "We go in hard! Full speed, hit the
  Laser-class!"), a generated mate acks, and the pick goes to the host (`Story.kd_player_pick`; a client sends sortie_ev
  "kd_pick", NET_PROTOCOL 82). The flight takes it up once the order's words are over (ORDER PACE). Unpicked after 9 s
  (`KillDoctrine.PLAYER_WAIT`), the AI's suggestion goes.
- **Skips.** cool has no take of me_rw_strike_a or me_rw_grind_b; h4 none of me_rw_grind_a (they never passed QC).

## 6 > ALL > 0 FLIGHT ORDERS (the flight lead's orders, 2026-12-22)
- **What it is.** When you lead the flight (`WeaponsOrder.player_leads`) and it has an AI wingman, key 0 under ALL is FLIGHT ORDERS. It opens a fourth ring. `scripts/lead_orders.gd` runs them; docs/wing_ai.md "THE FLIGHT LEAD'S ORDERS" has what each does to the AI.

  | Key | Order | Your call |
  |---|---|---|
  | 1 | FOLLOW ME | me_rw_steady_b ("Stay close! We're ALL getting home!") |
  | 2 | DEFEND THAT POINT | none recorded: silent |
  | 3 | STAY IN FORMATION | me_rw_steady_a ("Steady! Hold the formation!") |
  | 4 | SPLIT IN TWO | silent |
  | 5 | NO ORDER | silent (greyed out with no order in force) |

- **KILL ORDER first.** While a Laser-class kill's doctrine is to be picked, key 0 is KILL ORDER as before (9 s at most).
- **The point.** DEFEND marks where you aim at the ground as you press 2 (a BETA in your sights: its feet), else the waypoint, within 1500 m. Refused with a toast: nothing marked, in the water, in a Laser-class's sight.
- **When they act.** The HUD shows the order at once. The AI go once the call's last word is out: the first about 1.1 s after it, the last about 1.6 s (docs/wing_ai.md). One of them always acknowledges.
- **Silent orders** (a category with no `lines`) put nothing of yours on the air, so they don't count as a bark for the cooldown.
- **Categories.** `"flight_order"` in data/radio_lines_wheel.json. New categories go at the END of the list: the wire carries the place in it.
- **Co-op.** A guest who leads sends the usual `rw`, with the point as `p`. The host refuses it from any slot but the lead's, or with a point out of reach of their machine. The order in force goes to every HUD as fx `lord`. NET_PROTOCOL unchanged: an older client ignores both, and only the same version can join.

## Wingmate replies
- **When.** The wing never answers before the line is out. A reply is queued when the bark goes on the air, due after its length plus a human beat (0.7-1.4 s). It's a "clear" reply (`PilotRadio.queue_reply`), so it also waits for the air to clear, and it's dropped if the air never clears.
- **Addressed to a generated mate.** That mate answers (85%).
- **To the flight.** A random living generated mate answers (75%). After a battle cry or grief, a second mate sometimes echoes 1-2.6 s later.
- **Replies by category.**

  | Your bark | Their reply |
  |---|---|
  | CATCHPHRASE | ack / n_promise |
  | BATTLE CRY | engage / ack |
  | RAGE | n_react_hit / n_alive (concern, by your name) |
  | THANKS | ack |
  | COVERING | thanks (to the one covered) / ack |
  | I'M HIT | n_react_hit |
  | STEADY | ack |
  | GRIEF | wingdown / grief |

- **No reply.**
  - Humans answer for themselves.
  - Zero wing and story casts have no generated barks.
  - There's no mood hook: barks are flavour, never a buff.

## Cockpit gesture
- **The wheel opens.** The left thumb taps the throttle's comm hat (`ptt`, the sw_hat click).
- **The bark goes out.** The thumb keys the PTT and holds it down for the whole transmission (`ptt_hold`: its duration is the line's length, passed through `Cockpit.gesture(name, dur)`). Flight inputs don't lift it. It lets go as the line ends.

## Co-op (NET_PROTOCOL 66)
- **The event.** A `rw` sortie event: `{s slot, w who, c category, i variant, v voice, n seq, r replies}`.
- **A client's bark.**
  1. The client plays it at once and sends it to the host.
  2. The host checks it: the sender's own slot, at most one every 2.5 s, a real category.
  3. The host plans the replies, plays it, and relays it to everyone.
  4. The sender only takes the replies from the relay.
- **The host's or solo's bark.** Planned and relayed directly.
- **How others hear it.**
  - The speaker's own pilot voice, under their callsign: speaker `H<slot>` in `Radio.CAST`, with their face from `Net.looks`.
  - The subtitle is shown like any radio line, and logged to the datalink.

## Tests
- **QA.** `python tools/qa_sweep.py --only "radio_wheel"` runs four jobs:
  - `radio_wheel_supply`: the 6 9 0 test. SUPPLY is not offered before the guns are ready; then the call, the request after it and CP's answer after that; SUPPLY is not offered again.
  - `radio_wheel`: the solo test. Keys 6 1 1, then 6 0 2, and a refused third press; a generated mate replies.
  - `radio_wheel_supply`, then the refusal: my rifles emptied with the supply on its way, CP's ring offers WITHDRAWAL - OUT OF AMMO, 6 9 1, CP answers `st_sj_cp_rw_deny` after the call, and nobody withdraws (RADIOWHEEL DENY PASS).
  - `radio_wheel_withdraw`: the grant. 6 9 offers no withdrawal while the flight's up; the AI wing is lost at 30 s (`--sortie-alone-at`); WITHDRAWAL - FLIGHT LOST shows; 6 9 3; CP's `st_sj_cp_ack_rtb` comes after the call; the flight is withdrawn (`rtb_abort`), on the record as WITHDRAWAL APPROVED BY CP: FLIGHT LOST.
  - `radio_wheel` also opens 6 9 first: CP's ring holds only COMMAND calls, and no withdrawal while nobody's dry or alone. 6 0 holds none of them.
  - `mp_radio_wheel`: the co-op test. The client barks, then the host; each hears the other, and the client gets its own relay. Then the client empties its rifles, 6 9 1, and hears the host's CP answer it (`st_sj_cp_rw_stay`: the flight still has a load).
- **Flags.**
  - `--radio-wheel-test`: the solo test.
  - `--radio-wheel-mp=send|hear`: the co-op test.
  - `--radio-wheel-withdraw` (with `--sortie-alone-at=<s>`): the FLIGHT LOST grant.
  - `--radio-wheel-dmg` (with `--invuln`): both legs blown off at 25 % propellant, 6 9 8: the no-legs report and `st_sj_cp_rw_dmg_legs`; then propellant 0, 6 9 8: the no-legs-no-propellant report and `st_sj_cp_rw_dmg_dry` (RADIOWHEEL DMG PASS).
  - `--radio-wheel-shots=DIR`: screenshots (a windowed run).
  - `--rwlog`: the wheel's log lines.
- **Screenshots.** deliverables/radio_wheel/.
