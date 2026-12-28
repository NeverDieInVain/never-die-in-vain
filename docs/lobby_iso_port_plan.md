# Porting the lounge onto the iso base (plan, 2026-10-29)

The game's lobby is still the old 2D lounge (`scripts/lounge.gd`, ~7200 lines, `lounge.tscn`). It runs everything between sorties:
- the multiplayer lobby
- the mission board, briefing and launch
- the captain and the other NPCs
- bedrooms, wardrobe and recruitment
- chat and romance
- BETA-BASH, pool, jukebox, Peepmaster, TV and the CRT

The iso base (`scripts/chibi_lobby.gd`, `scripts/iso_room.gd`, `data/iso_rooms/`) has the rooms but none of these systems. This plan moves the systems across, a phase at a time. The old lounge keeps working until the iso base matches it.

## Approach

**Extract, don't copy.** Most of what the lounge does is logic and UI that doesn't depend on the 2D world:
- the board, prime, ready and launch rules and the phase machine
- the panels: CharChat, Wardrobe, TsfNet, MissionWatch, BetaBash, Pool, CrtTerminal, TvView, PauseMenu
- the net messages

That code moves out of lounge.gd into shared classes. Both lobbies call those classes, so each core behaviour has one shared system ([shared-systems] rule).

**The world is new.** Positions, seats, doors, navigation, the camera and the figures are 2D-pixel-bound in the old lounge (LobbyLayout, ChibiSprite, AStarGrid2D over walk rects, the painted door leaves, Camera2D framing). The iso base already has its own versions in metres:
- walking
- sliding doors
- seats
- the cut-away and room veil
- the 3D Chibi

What the iso base still lacks is furniture collision, navigation for NPCs, and interaction points.

**Not the LoungeBase3D bridge.** That projects the old 2D layout into 3D. The iso base's layout is different, so the bridge can't carry it.

## Phases

1. **Rooms the base still lacks** (renders shown before anything is built). Some of the old lounge already has props in the iso base: the rec room (TV, jukebox, Peepmaster, pool, the table for BETA-BASH), the washroom, the office, and the hangar (TSF terminal, sim pods). Still to add:
   - **The READY ROOM** (the Developer 2026-10-29: "a room from the corridor that also leads to the mission briefing room"). It's 8×6 m at (18, 8), entered from the hall's door at x 21. Its north door leads into the briefing room, which moves up to (18, 0). Pilots then walk in behind the seats, facing the screen, and the briefing room's west door into the hangar stays. The ready room holds:
     - the MISSION BOARD, MISSION WATCH and sortie ticker
     - the ARCHIVE desk
     - the ready bench
     - the CRT desk
   - The Hall of Heroes wall.
   - The main entrance, for arrivals.
   - Eight claimable bedrooms off the corridor (it has five doors now).
   - Possibly a galley.
   - A WARDROBE and a RECRUIT console. The quarters is the obvious place for them.
2. **Iso interaction layer**:
   - "use" points in the room JSON (kind, position, facing), so E opens the nearest one, with a floating prompt over a 3D point.
   - Seat kinds: ready, computer, tv, cards, bench.
   - Furniture collision from prop footprints.
   - Room music zones.
3. **Extract the sortie flow** out of lounge.gd into shared classes:
   - board UI and prime rules (story lock, wing, grade, map, flight)
   - phase machine: idle, seating, briefing, launch
   - ready and countdown
   - launch, and the return after a sortie

   The old lounge switches to these classes first, so its tests prove the extraction changed nothing.
4. **Single-player loop in the iso base**:
   - Board, then prime.
   - Kurenai walks from her office to the briefing room podium. She needs a 3D walker and a nav grid over the room rects and doorways.
   - Sit, and the briefing plays on the briefing_v2 wall screen (BriefingScreen's plotter and Projector rendered to a texture, as the classroom video already is).
   - Ready, launch, and come back in through the hangar.
   - Menu entry behind `--lobby=iso` until it's solid.
5. **Amenities**, mostly wiring existing panels to use points:
   - TV, jukebox, Peepmaster, pool, BETA-BASH at the rec table, CRT, archive, wardrobe, recruit
   - showers, lockable stalls, basins and mirror
   - the hangar TSF terminal and livery
   - the sim pods, which open TRAINING
6. **NPCs**:
   - AI wingmates walking to their briefing seats
   - roster pilots idling and chatting
   - the Hotaru cast and Col. Kuze
   - romance follow and visits, chat bubbles over the 3D figures
7. **Bedrooms**: claim, the sealed-room flowers, the iso interiors, and the furniture edit mode in 3D. This is the biggest single piece.
8. **Multiplayer**:
   - lounge state in metres plus a room id
   - the same message set otherwise
   - a protocol version bump so old and new lobbies never mix
   - net.gd and bug_note.gd check for the lounge scene by its path; they must recognise the new one
9. **Switch over**:
   - port the ~40 `--lounge-test-*` checks
   - point the menu, intro, firing squad and main return at the iso scene
   - the old lounge stays behind `--lobby=old` for a while, then gets mothballed

## Order and checkpoints

Phases 1–4 give a playable single-player loop: walk in, prime, brief, fly, come back. That's the first point where the Developer can play it in Play. Phases 5–7 bring it to feature parity. Phase 8 makes it the multiplayer lobby. Phase 9 retires the old lounge.

Each phase is screenshotted and reviewed before the next one starts.

Throughout: performance first, so friends on weak PCs can play.
- Rooms that are out of view stay hidden.
- NPCs in hidden rooms simulate without drawing.
- The POTATO preset has to hold.

## Progress

- **Phase 1:** the ready room, 2026-10-29.
- **Phase 2:** use points, the E prompt and furniture collision.
- **Phase 3:** `SortieFlow` (scripts/sortie_flow.gd).
- **Phase 4a:** `MissionBoard` (scripts/mission_board.gd).
- **Phase 4:** the iso base runs the single-player loop on them:
  - board, then prime
  - Kurenai walks from her office to the podium
  - sit, then R
  - voiced briefing lines, with the wall screen showing each line
  - R again, then the countdown
  - launch, and back into the hangar (`Game.lobby_scene`)

  Test it with `--sortie-test=<dir>`.

  Not yet in phase 4:
  - the tactical plotter (BriefingScreen is tied to the old lounge's 2D room)
  - a guest briefer at the podium (Kuze's lines are voiced while Kurenai stands there)
  - AI wingmates in the seats
  - the debrief news on return
  - a menu entry
- **Phase 5:** jukebox and music (`LobbyMusic`), Peepmaster (`LobbyPanels`), mission watch, TV, and the sim pods opening TRAINING. Room signs: steel plates over the doors, floor stencils, thresholds.
- **Phase 6:**
  - `IsoWalker` and a nav grid.
  - Kurenai, and Col. Kuze for his own briefings.
  - AI wingmates walk to the briefing seats.
  - The roster (`IsoRoster`) sits about with banter; E talks (CharChat).
  - Pool, BETA-BASH and the CRT terminal run through `IsoGamesHost`.
  - Furniture audit: square table, mess chairs, pool table, ping-pong.
  - **Moved out of phase 6:**
    - romance "come with me" (LoungeFollow) goes to **phase 7**, because it's built round visiting your own bedroom
    - the Hotaru Flight cast (LoungeCast) goes to a new **phase 7b**, ported with the prologue's start in the iso base
- **Phase 7:**
  - The quarters: a 32 m corridor with quarters 01–08 along its east side, each a 6 × 4 m room with the catalogue's issue furniture.
  - Doors: free rooms and your own open; another pilot's stay shut; a fallen pilot's room is sealed, with a memorial outside.
  - The corridor's floor names each room and its holder.
  - Claim a room at its desk (the host writes the record).
  - In your room: TSF-NET with the COMMISSARY (furniture, chits from user://bedroom.json), the wardrobe and your BETA-BASH cards.
  - B: edit mode (pick up, move, turn, store; the layout is saved as "iso").
  - Romance "come with me" (`IsoFollow`, through CharChat): she follows you and visits your room.
  - Tests: `--quarters-test`, `--follow-test`.
  - Not yet:
    - posters on the bedroom walls
    - the iso pilot wearing the wardrobe's look (she isn't your record's pilot yet)

- **Phase 8:** the iso base as the multiplayer lobby, 2026-10-29.
  - `IsoNet` (scripts/iso_net.gd) answers the old lounge's message set:
    - hello, server, claim
    - prime, wing, mission, sortie / back
    - ready / phase / countdown / launch (through SortieFlow)
    - the games' bb_ / pl_, juke, vend, follow, typed chat
  - Other humans are walkers in cyan. Their lounge state is in metres: [x, z, yaw, move, seat, room]. Seat and room are indices into the base file, so they match on every machine.
  - A human taking a chair bumps a roster pilot out of it.
  - The leader waits for the humans seated in the briefing room.
  - ENTER opens typed chat: a bubble over the speaker, and the chat log.
  - "Come with me" is seen on every machine: another pilot's partner follows their walker and sits in their room.
  - Online, the iso pilot wears your saved pilot's hair, eyes and skin, so pilots can be told apart.
  - No protocol bump. The lobby is a new LobbyLayout variant, "iso", and the join handshake already refuses a host and guest on different lobbies.
  - MULTIPLAYER → LOBBY toggles OLD LOUNGE / ISO BASE (saved; single player follows it too).
  - bug_note.gd recognises the iso scene: input is held, and it has an ISO BASE section.
  - Test: `--mp-test=host:DIR` / `client:DIR`, two processes on port 7797.
  - Not yet:
    - romance asks between two humans (LoungeRomance's romance_ask / reply)
    - the old lounge's ID card on approach
- **Phase 9 (switch-over), 2026-10-29:** the iso base is the game's lobby.
  - `LobbyLayout.iso()` is true by default. The old lounge is still there: MULTIPLAYER → LOBBY (saved as [display] iso_lobby), or `--lobby=old` / `--lobby=hub|h3c`.
  - The menu, the intro's end, the firing squad and a sortie's return all use `LobbyLayout.scene()`. The join handshake compares `LobbyLayout.wire()`.
  - Shared systems drawn out of lounge.gd (it forwards to them):
    - `LobbyNews`: PERSONNEL, transfers, FLIGHT 2's news and clock, KIA / struck reports
    - `PilotEnlist`: the creator, the callsign step, the new-pilot / KIA / EXECUTED cards
    - `TsfTerminal`: paint and loadout
  - Extended or reused rather than drawn out:
    - `IsoRomance` extends LoungeRomance
    - `IsoCast` uses LoungeCast's data and story rules (phase 7b)
    - HallWall's panel
    - the board's RECRUITMENT and FLIGHT 2 tabs
  - Arriving: the news, the cards, the enlist (refined model, her own 3D figure as the preview), the half-done intro, the callsign prompt, the stand-in sync and the prologue's board.
  - Every walker is in the refined style (`ChibiLobby.iso_look`).
  - New in the iso base:
    - the hangar's TSF TERMINAL
    - the Hall of Heroes wall in the main hall
    - RECRUITMENT at the C.O. office console
    - the washroom (showers, toilets, the mirror)
    - bedroom posters
    - the ID card online
    - the Esc menu
  - Tests (the iso base's own, in place of the old `--lounge-test-*` set, which still covers the old lounge):
    - `--sortie-test`
    - `--mp-test=host|client:DIR`
    - `--quarters-test`, `--follow-test`
    - `--enlist-test`, `--romance-iso-test`, `--cast-iso-test`
  - Not done:
    - the Hotaru cast keep their own pixel heads (their faces) on the refined body
  - Dropped (the Developer 2026-10-30, "no need"): the old lounge's TV-corner dance floor and lecture-hall projector.
- **After the switch-over, 2026-10-30:**
  - The tactical plotter (BriefingScreen) runs the iso briefing room's briefings on its wall screen: the picture on the
    screen's glass (`brief_wall`), the seated camera in on the screen, the briefer's portrait, subtitles and controls
    as in the old lounge, the newcomers' welcome first (`PilotGen.welcome_pre` / `welcome_done`, shared).
    `--sortie-test=DIR --sortie-mission=story_02` shoots its first steps.
  - PING-PONG at the rec room's table (`scripts/ping_pong.gd`, a timing game against the nearest roster pilot).
    `--use --at=39.6,23.5 --pp-auto` plays it by itself.
- **The hub relayout, 2026-10-30 (BUILT the same day, `tools/iso/hub_layout.py`, run once):**
  - Base: hangar / briefing / ready keep their world places (the plan's metres less 3, 2); the old main hall, Hall of
    Heroes room and quarters corridor are out of the base (their files kept). The wall of names is the lobby's (3.6 m,
    the north-west corner). The bedrooms are 4 x 6 off two wing corridors, each owning a door on its SOUTH edge
    (`"side": "s"`, drawn on the corridor's north wall); a layout saved in the old 6 x 4 room falls back to the issue
    places. `--see-all` lights every room for an overview shot.
  - The Developer's sketch, refined with GPT: a central lobby (about 13 x 10 m) with briefing -> ready room -> hangar
    to the north, the classroom and office west, the bedroom hall from the lobby's north-east corner to two wings of
    four, the showers under wing 2 (a back door from its hall), the rec room at the south-east by the entrance, the
    memorial as an L in the lobby's north-west corner (north wall left of the ready-room door + west wall), the sim
    pods in a railed bay in the hangar. Plan: `tools/_dbg/base_plan.py`; crude iso view: `tools/_dbg/base_plan_iso.py`
    (camera yaw 45, the game's south-east view, kept).
  - The lobby's look, chosen from the trial (`--room=lobby_trial`): polished blue-grey granite floor with steel strips
    (`assets/iso/skin/floor_granite.png`), steel bulkhead walls (`wall_bulkhead.png`), steel trim and caps (kit
    `_cool`), cool fluorescent ceiling lights (`ceiling_lights` + `ceiling_cool`) in place of the small wall-lamp
    pools. Other rooms may mix in the warm set (walnut wainscot, cream marble...); `--skin-floor=` / `--skin-wall=`
    compare any of `assets/iso/skin`.
