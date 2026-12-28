# NDIV game operations: for AI assistants

The player wants a mission made in Never Die in Vain. In this version that means a custom mission, whose file is called a game operation: one of the game's own missions, on its own map, with changes. The game flies it with its own systems, so it plays like the real mission.

1. Read [OPERATIONS.md](OPERATIONS.md). It has the format, every change, placement, event and CP radio line. "What players ask for" has the usual requests and what each is in the file.
2. Pick the mission from the table there and read its sheet in `operations/`. Use only the unit ids, groups, stages and voiced lines the sheet lists. `changes` has each rule the mission takes and its values, `flight_start` is where the player's flight comes in, `front` says which side the BETA come from and which side is behind the line, `fight_beat` is the stage times count from, and `places` has the towns and other places the player names. Place things by those positions: x is east, z is south, in metres. `operation.schema.json` has every field with its values and limits.
3. Start from an example in `examples/` if one is close. `place` and `events` go inside `changes`.
4. Write the file in a writable folder of your own. Then check it:

   ```
   MISSION_KIT\check-operation.cmd "C:\absolute\path\to\your operation.json"
   ```

   The last line it prints is the result, as JSON. `"ok": true` means the game will open it, `orders` says what it will fly, and `added`, `moved`, `removed` and `events` should match what you wrote. Otherwise `problems` has every problem at once, each with its `path` in the file and, where the game can tell, a value to `try`. Fix them all and check again. Read `warnings` too: the file flies, but something in it may not do what you meant. It takes under a minute. A second path ending in `.png` gets a picture of the map with your units on it: look at it if you can.
5. Fly it with nobody at the controls:

   ```
   MISSION_KIT\test-operation.cmd "C:\absolute\path\to\your operation.json" 15
   ```

   15 is the minutes of mission to fly. It prints what happened as JSON. Start with `notes`: events that never fired and what they were waiting for, waves that never came, a flight out of rounds. Change the file, check it and fly it again until the mission plays as the player asked. A short one takes a few minutes; 25 minutes of mission can take 20.
6. Copy the checked file into the player's operations folder (OPERATIONS.md, "Saving and checking") and report as that section says.

Don't change the game's own files.
