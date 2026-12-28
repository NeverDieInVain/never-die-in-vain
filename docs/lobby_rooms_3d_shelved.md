# The 3D ROOMS lobby: shelved 2026-10-25

The Developer: "save the nu-lobby 3d stuff for posterity and possible future re-use but roll back to old lobby". The
painted hub (LobbyLayout "hub") is the default again.

**What's kept, and how to see it:**
- Run with `--lobby=rooms` (or set [display] lobby = "rooms"). Every piece of code is still in the tree.
- The state as shelved is tagged in git: `rooms-lobby-3d-2026-10-25`.

**What it is:**
- **The rooms:** every room is a Blender build on the room kit (tools/blender/roomkit.py and the room scripts: lobby,
  briefing, hall, office, classroom, washroom, hangar, bedroom, corridors), exported to assets/lounge/<room>/<room>.glb.
- **The layout:** the Developer's base layout. Briefing is north of the lobby, the hangar south, the dorm corridor west
  (with QUARTERS B up its stem and the washroom at its end), and the entry corridor east (office, classroom, the Hall of
  Heroes, the base door).
- **Layout files:** tools/rooms_export.py writes them to assets/lounge/rooms/*.json.
- **Drawing:** scripts/rooms_world.gd draws one room at a time over the base's 2D/3D bridge (scripts/lounge_base3d.gd).
- **Time of day:** room_light.gd has day / evening / night presets; the lobby was set to day permanently.
- **Test:** scripts/lounge_rooms_test.gd walks through every door (21 walks).

**Still used elsewhere:** the single-player intro (scripts/intro.gd) runs its scenes in these 3D rooms through
room3d.gd's STAGE mode, so the room builds and room3d stay live code.
