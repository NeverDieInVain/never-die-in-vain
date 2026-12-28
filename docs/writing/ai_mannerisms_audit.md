# AI-style writing audit (2026-11-18)

Started at the Developer's request: "very AI-like mannerisms ... like 'scraping it off' when a sword clears a tank class. That kind of 'X, so Y' writing style."

The scan looked at every string in `scripts/*.gd`, plus `data/radio_lines.json`, `data/pilot_pool.json` and `data/debug_scenes.json`. Log, print and command-line strings were skipped.

## The tells

| # | Tell | Example in the game now | Plain version |
|---|------|-------------------------|---------------|
| 1 | **Colon chains.** "X: Y: Z" used instead of a sentence. | `SHIELD WORN THROUGH: CAST ASIDE` | `SHIELD DESTROYED` |
| 2 | **Narrating verbs.** The text describes the action as a story would, when it should state the outcome. | "the sword on its side scrapes it off" | "the sword knocks it off" / "auto-clears it" |
| 3 | **"the X's Y" possessive stacks** | "the units' own thrust, flared for the touch" | "landing thrust" |
| 4 | **Parenthetical asides**, often more than one per line | "LMB cut (click: the combo)" | "LMB cut, click again to combo" |
| 5 | **Defensive "never / the same / identical"** | "The CPU spent on what you see and hear, never on what happens" | "Visual CPU work only. Gameplay is unchanged." |
| 6 | **"OFF: none of that" / "OFF: a steady view"** | (in most settings hints) | "OFF disables it." |
| 7 | **Poetic compression.** Articles and verbs are dropped so the line reads like a riddle. | "LASERS RECHARGING - THE WINDOW: CALL IT, GO IN" | "LASERS RECHARGING - GO NOW" |
| 8 | **Developer quotes and dates in player text** | "Retired (the Developer 2026-10-13: ...)", "OFF (every preset, the Developer 2026-11-12)" | Remove them. Notes like these belong in code comments. |

## Where it is, worst first

1. **Settings hints** (`scripts/game.gd`, about 45 strings).
   - Almost every hint is a long colon chain with asides.
   - Some quote the Developer or name internal layers ("graphics layer 2").
   - Examples: EFFECTS & ANIMATION, AMBIENT OCCLUSION, VSYNC, SPEED FX, CLUTTER, RENDER THREAD.
2. **F1 controls help** (`scripts/hud.gd` lines 117-156, about 35 lines).
   - Example: "C C in the air: the units cut, FREEFALL (lands as hard as the fall)   C again: relit, RETRO-BURN down (hold C: the units' own thrust, flared for the touch; let go: brakes)".
   - These lines are dense enough that they're hard to use as a reference.
3. **Weapon prompt strips** (`sword_cqb.gd`, `cqb_knife.gd`, holster).
   - "TYPE-65 KNIFE [%s] stab (a Tank-class on the hull: stab it off) [5] away"
   - "ONE TYPE-79 FITTED: [5] alone draws it (dual swords: a sword on each pylon)"
4. **Auto-config results** (`auto_config_logic.gd`, `auto_config_panel.gd`).
   - "This PC's CPU can't hold 30 fps in the heaviest fight even at the lightest settings: everything set to its lightest."
5. **In-flight toasts** (a handful).
   - `SHIELD WORN THROUGH: CAST ASIDE`
   - `%s TOOK THE STINGER - TORN AWAY`
   - `THE HEAVY LASER-CLASS'S SHOT IS SPOILED`
   - `LASERS RECHARGING - THE WINDOW: CALL IT, GO IN`
   - `PAINTED OUT - hold your fire, the bout goes on`
   - `FORT-CLASS DOWN: NEUTRALISED`
   - `NO ARMS LEFT: YOU CAN'T SHOOT BACK`
6. **Menus, lobby, mission board, pause, pool table, inventory** (about 60 strings).
   - "Wingmates lost this sortie: no do-overs."
   - "Click: one between the lips."
   - "No answer from everyone: bots take the empty seats."
   - "Off the record: nothing is saved."
   - "Captain Kurenai's wing: two flights of four, you the fourth of flight 1 ..."
7. **Debug scene blurbs** (`data/debug_scenes.json`). This is where "scrapes it off" lives.
   - Only the Developer reads these, but they're written in the same style throughout.
   - "with nothing pressed the blade scrapes it off where it ..."
   - "the kick's whip (one most times, sometimes two) and the plant"
8. **Radio and voiced lines.** These are mostly fine because they were written and passed for natural speech.
   - Only 19 of 1726 use colons, and most read naturally out loud.
   - Separate problem: three lines say Laser-class **"nests"**, which breaks the terminology rule. Two are in the LASERJAGD brief, one is "The eastern nest is still up."

## Not touched

- Code comments and logs. Only the Developer reads them, through me.
- Character chat prompts (`char_chat.gd`, `fallen.gd`, `romance*.gd`). These are instructions to the AI, not text the player sees.
