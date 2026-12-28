# NDIV mission kit: custom missions

A custom mission is one of the game's own missions, on its own map, with your changes. Its file is called a game operation. Hold THE SEAWALL for a set time with no scripted breach, make the waves endless, leave out the Laser-class, place your own tanks and BETA herds, and add events. It flies as the real mission, with its wave director, allies and voiced radio. Fly it from CUSTOM MISSIONS on the main menu.

You can make one in the game (DEVELOPER MENU > MISSION BUILDER), or have an AI assistant write the file for you. This folder is for the assistant:

- [OPERATIONS.md](OPERATIONS.md): the file format, every change, event and CP radio line, and where to save.
- `operations/`: one sheet per mission: its units, BETA groups, stages, voiced lines and named places, with positions.
- `operation.schema.json`: the file's JSON Schema.
- `examples/`: finished operations: placed units and events, wave sets, an escort, an intercept.
- `check-operation.cmd`: checks a file with the installed game, as the game does when you open it. It names every problem at once, and can draw the map.
- `test-operation.cmd`: flies a file with nobody at the controls and prints what happened.

Keep this folder next to NDIV.exe.
