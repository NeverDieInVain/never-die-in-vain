# Lounge layout v2 (2026-10-13)

The Developer's hand-drawn plan, "based on the original lobby design, expanded". Plan image:
`docs/lounge_layout_v2_plan.png` (`tools/lounge_props/lobby_v2_plan.py`). Every rectangle lives in
`tools/lounge_props/lobby_v2_layout.py`, mirrored in `scripts/lounge_lobby.gd` (LoungeLobby).

```
 BEDROOMS 1-4 | BARRACKS | 5,6 / 7,8 = WEST CORRIDOR = THE HALL ================== CAPTAIN'S CORRIDOR
   (side doors)  spine     (side doors)  N: BATHROOM    N wall: games . MISSION BOARD . BRIEFING . ARCHIVE . KITCHEN
                 WARDROBE                S: CLASSROOM   centre: the mess table          N: HALL OF HEROES, C.O. OFFICE (end)
                                                        S half: REC 1 (TV, couch) . HANGAR stairs . REC 2 (pool, dance floor)
```

## How it is built

Still one 2D pixel-art picture (`assets/lounge/lobby.png`) for the "lounge" area, so every system that
works in the lobby (nav grid, seats, roster, cast, walkers, dance floor, pool, fixtures, the lounge
state online) keeps working unchanged. `tools/lounge_props/lobby_v2.py` composes it:

* **The hall** uses the hub's kit: the old hub picture's north wall (MISSION BOARD, BRIEFING door,
  ARCHIVE) and its mess table are pasted at their old coordinates, so the hub's coordinates in the
  scripts still hold. The rest is drawn from the hub's floor and wall profile: a straight north wall,
  side walls with the corridor gaps, and a new south wall. The hangar stairs move down 260 px to it.
* **The corridors and the barracks** use the dorm (quarters.png) kit: its floor, its wall with lamps
  and keypad doors, and its side walls.
* **Props**: kitchen run and free-standing TV unit, new GPT renders cut by `cut_prop.py`
  (`docs/gpt/images/lounge-kitchen-counter-*`, `lounge-tv-unit-*`). The couch, armchair, coffee table,
  bar and stools, arcade, darts and cue rack are cut from the rec room picture.
* **Rooms behind doors**: the bath block and the lecture hall (now the CLASSROOM) are pasted below the
  plan in the same picture, each walled off with a south door. Their corridor doors are "teleport"
  doors within the lounge area (`to: "lounge"`): a fade, like the briefing room. The camera is
  clamped to the zone you're in, so the rooms never show each other.

## Old to new

| Old | New |
|---|---|
| Hub (mess table, board, watch, archive, briefing door) | The hall, same coordinates; walls straightened |
| Hub sofa corner (seats 12-16) | Stays: the sofa nook, west of the table |
| C.O. OFFICE door (hub east wall) | End of the captain's corridor (north wall) |
| HALL OF HEROES door (hub south wall) | Captain's corridor north wall |
| Hangar stairs (hub south) | New south wall, middle (+260 px) |
| Dorm corridor (bedrooms 01-08, benches, lockers) | Barracks spine: 1-4 west wall, 5-8 east wall (side doors); benches at each end |
| WARDROBE terminal | Barracks, against the spine's north wall |
| Bath block (behind the dorm's side door) | BATHROOM, behind the west corridor's north door |
| Lecture hall (east of the rec room) | CLASSROOM, behind the west corridor's south door |
| Rec room TV, sofa, armchair | REC AREA 1 (south-west): free-standing TV unit, couch facing it |
| Rec room pool table | REC AREA 2 (south-east), compact: scaled to 0.56 (still opens the 8-ball game) |
| Dance floor, jukebox | REC AREA 2 |
| Bar and stools, PEEPMASTER | Kitchen: breakfast bar, the vending machine by the counter |
| Darts, arcade, cue rack | Games corner, the hall's north-west |
| STORES door (the old QUARTERS door) | Gone |
| Kitchen | New: counters, fridge, hob, coffee along the north wall's east end |

## Sizes (lobby px; a chibi's footprint is 28 px)

| Space | Floor |
|---|---|
| Hall | 2200 x 870 |
| West corridor | 575 x 180 |
| Barracks spine | 280 x 1050 |
| Captain's corridor | 875 x 130 |
| Picture | 4660 x 2580 (one texture, uncompressed like the old 7153 x 1130 one) |

## Navigation, seats, multiplayer

* `lobby_v2.json` carries the plan's walk and block rects, the doors (bedrooms as side doors, the
  corridor doors, the hangar stairs), the seats added (benches, couch, armchair, breakfast bar) and the
  points (WARDROBE, PEEPMASTER, jukebox, darts, arcade, pool, TV screen, dance floor). Seat indices
  are unchanged (LoungeLobby.SEAT_*), so the roster, the cast and the online seat values still match.
* The bathroom and classroom doors are pairs within the lounge area (`to: "lounge"`); LoungeLobby
  lists them as `links`. LoungeNav routes a walker through one (a `JUMP` in the route; `LoungeWalk.route_legs`
  makes it a door leg), so roster pilots in the classroom still walk to the briefing.
* Online it is still area "lounge" with absolute coordinates: a guest's avatar going through the
  bathroom door snaps to the far side. NET_PROTOCOL 39 (the coordinates moved).

## Performance

One background sprite, as before (4660 x 2580 now, against 7153 x 1130: about 40% more texture
memory, the same single draw). The chibis off camera don't render (`in_view`), and the camera keeps to
your region. The new props are a few sprites (PEEPMASTER, jukebox, WARDROBE, pool table as before);
the TV, kitchen and the rest are in the picture. Nav routes stay about 2 ms (the lobby test times 86).

## Tests

* `--lounge-test-lobby=DIR`: LOBBY TOUR (every room through its door and back, real input), nav to every
  usable and seat, eight walkers (two through the bathroom / classroom doors), seats, bath, rec, classroom.
* `--lounge-test-walk=DIR`: every point in every area reachable and leavable (the lobby floods from every door).
* `--lounge-test-lobbyshots=DIR` (windowed): the screenshot list, `lounge_v2_*.png`.

## Rebuilding the picture

`python tools/lounge_props/lobby_v2.py` (then re-import). `--preview OUT.png [--crop x0,y0,x1,y1] [--scale s]`
writes a preview only. `python tools/lounge_props/lobby_v2_plan.py OUT.png` draws the schematic.
The old `lobby.py` is superseded: it would write the v1 strip back.

## Open questions for the Developer

* The sketch shows the barracks rows split into north and south halves (16 cells drawn, only "1 to 4"
  and "5-8" labelled). Built as 8 bedrooms (one per wing slot): 1-4 down the west wall, 5-8 on the
  east wall, two either side of the corridor.
* The Hall of Heroes is not on the sketch: put on the captain's corridor (on the way to the C.O.).
* The sketch's west corridor reads as one corridor with the classroom door on one side and the
  bathroom door on the other; built that way.
* The pool table is decorative-sized but still opens the 8-ball game.
