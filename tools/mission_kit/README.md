# NDIV Mission Kit (the project's plan builder kit)

This is the project's copy for the OLD MISSION BUILDER (plans, `ndiv.plan.1`). The kit that ships with the game is for game operations: `kit_README.md`, `OPERATIONS.md` and `check-operation.cmd`. Every key a mod can set is in [docs/MOD_REFERENCE.md](../../docs/MOD_REFERENCE.md).

Open this folder in a desktop coding agent such as Codex or Claude Code, or give it the absolute path to **AGENTS.md**. If its workspace is restricted to one folder, open the game directory instead and point it at **MISSION_KIT/AGENTS.md**. It needs permission to read and write your drafts, launch the adjacent game executable headlessly, and write to the mods folder for installation. A web chat without local tools can still return JSON for you to open in the game.

## Try this prompt

> Read MISSION_KIT/AGENTS.md. Build a fighting retreat on Asagiri. Give me four flyable F-15s covering twelve tanks and send in three waves of BETA. Deploy a reserve if half the tanks are lost. Make it possible to win as a spectator. Test it for five minutes of game time and adjust the BETA numbers to aim for 25 percent allied losses. Keep the best tested version, install it as a new mod and tell me how it went.

The desktop agent uses its own session. The kit never asks for an API key. The in-game AI planner uses **Settings → AI Chat**. Select OpenRouter, Ollama (This PC), Ollama Cloud, or Other for an OpenAI-compatible Chat Completions endpoint such as OpenAI or LM Studio. Set the address, model and key required by the chosen service. The game has no separate native Anthropic API setting. Claude Code can use this folder directly. A cloud provider may charge for generation. Playing, validating, reviewing and simulating missions require no provider.

To inspect a complete example before building your own, try [Five Lanterns at Sakaigawa](../../data/ndiv_five_lanterns.json). The [walkthrough](FAQ.md#worked-example) explains how the evacuation, reserve flight, six phases and deadline interact.

## Play a mission

For hands-on training open **DEVELOPER MENU → OLD MISSION BUILDER → Mission Builder → Help** (F1). The [player manual](../../data/mission_builder_manual.txt) covers all three lessons, wave timing, orders, events, flight and sharing.

Open [the illustrated player guide](PLAYER_MANUAL.pdf) for maps, worked examples and a control reference. For a desktop agent start with AGENTS.md, FAQ.md, plan.schema.json and the JSON examples. The text manual contains the in-game chapters.

Try [Rising Tide](examples/rising-tide.json) for a five-minute defence with increasing groups, late Laser-class and a Fort-class. Use `python mission.py simulate examples/rising-tide.json --seconds 300`.

Open [Thirty Minutes at Kitayama](examples/thirty-minute-hold.json) for a timed defence with casualty refills. To test the full objective use `python mission.py simulate examples/thirty-minute-hold.json --seconds 1800 --progress`.

- For a local file choose **OLD MISSION BUILDER → Open Mission JSON** and open a `.json` or `.ndiv`. Pick **Edit Selected Mission** to revise it.
- For a folder or ZIP mod, enable the pack in **Mods**, restart and open **OLD MISSION BUILDER → My Missions**. The pack name appears in brackets. A shared ZIP belongs in the mods folder beside NDIV.exe. Avoid duplicate IDs.
- **Tab** selects a TSF. Hold **T** to fly it. **Backspace** hands it back. **Space** opens the tactical map in spectator mode.
- In the editor use **Share → Save to Mod** to add a mission to a folder mod or create one. This also enables the mod. Ordinary **Save** keeps a private draft.
- **Share → Export Mod ZIP** puts the current mission in Downloads. **Show in Folder** reveals the ZIP to send. Exporting includes unsaved edits and leaves installed mods alone. Recipients use the ZIP as-is.

See [the guide](AGENTS.md), [file and command reference](FAQ.md) and [examples](examples/). Keep this folder next to the matching version of the game.
