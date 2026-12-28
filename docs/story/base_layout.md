# The base layout: the rooms in the game's lounge (2026-10-25)

The Developer's plan (sketch, 2026-10-24): every red box is a door with a loading screen, and each area is drawn on its own.

- **Main lobby** (lounge area `lounge`):
  - north: BRIEFING ROOM;
  - south: the stairs down to the HANGAR;
  - west: the DORM CORRIDOR;
  - east: the ENTRY CORRIDOR.
- **Dorm corridor** (area `quarters`):
  - east: the lobby; west: the WASHROOM;
  - bedroom doors 01–04 on the north wall and 05–08 in the south rim;
  - the stem up to QUARTERS B on the north wall.
- **QUARTERS B** (area `quarters_b`): up the stem from the dorm corridor, with bedrooms 09–13 on its north wall (`Pilots.ROOMS` = 13).
- **Entry corridor** (area `offices`):
  - west: the lobby;
  - north wall: the C.O.'s OFFICE and the CLASSROOM;
  - south rim: the HALL OF HEROES, and the way on TO BASE (locked: the rest of the base isn't built yet).

## How it's built

- **Default lobby:** `LobbyLayout` variant `rooms`, the default since 2026-10-25. `--lobby=hub` brings back the old painted hub.
- **Layout files:** `assets/lounge/rooms/<room>.json`, written by `tools/rooms_export.py`. This one spec per room holds the floor, collision, seats (with seat heights), uses, doors, the people's points and routes, and `r3d` (what's drawn).
- **Drawing:** `LoungeBase3D` with `RoomsWorld` draws one room at a time:
  - its Blender build;
  - its lights and the time of day;
  - door leaves that slide open for anyone near;
  - the hangar's TSF;
  - the Hall's wall of names;
  - the bedroom's furniture.
- **Camera:** each room has a fixed camera, driven through the lounge's Camera2D so the 2D layers line up.
- **Doors:** a door between rooms shows a loading card (a loading-screen painting and the room's name) that fades off the new room (`lounge.gd` `_door_card`).
- **Test:** `--lobby=rooms --lounge-test-rooms=<dir>` walks every door and takes a shot of every area. At 17/17 it passes.
- **Corridors:** `tools/blender/corridors.py` (`dorm`, `entry`), on the room kit with several rim doors (`shell(south_doors=)`) and north-wall doors (`north_door`).
