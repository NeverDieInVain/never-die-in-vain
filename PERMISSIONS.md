# Permissions, and what to do if one is withdrawn

Some of this game was made by other people, who let the project use it. **That is their permission, not a licence you inherit. Any of them can take it back at any time, and then their work comes out.** Keep every credit in `CREDITS.txt`, in the game's credits page and here.

The project's author says every creator below gave permission (2026-12-28). "On record" is what the repository itself can show for it.

## Who made what
Each creator's models and sounds are in their own zip on the Releases page, so one can be taken down without touching the rest.

| Creator | Their work | Zip | On record |
|---|---|---|---|
| **EXcaliburK117** (无收入的咖喱棒), https://sketchfab.com/EXcalibur117 | `assets/tsf/`: `f4`, `f15`, `f16`, `t94`, `j16`, `j16f`, `ws16c`, and `a10k` (built partly from the F-4 and F-CK1). Twelve of the machines in `xinba/tsf/` too: f15us fc31 fck1 j8 j8f j9 j10b j11 j16od j20 j36 jf17 | `ndiv-by-excaliburk117-*.zip`; the twelve are in Xinba's | Written permission, 2026-11-12, for the models released on Sketchfab: free to use with credit and a link to the page. The Type-94 is CC BY 4.0. The F-15 came from an unreleased work file, which that message doesn't cover |
| **Giovanni Rossi** | `assets/tsf/rossi/` (three guns), `assets/cockpit/src/rossi*`, and the cockpit inside the F-15 | `ndiv-by-giovanni-rossi-*.zip`; the F-15's cockpit is part of EXcaliburK117's | Permission given to the author, 2026-12-02, credited under this name |
| **Xinba** | The tech tree: `xinba/`, `scripts/xinba/` | `ndiv-by-xinba-*.zip`; scripts and data are in git | Agreed with the author for the game. OK given again for this public repository (passed on by the author, 2026-12-29); whether that includes putting their code under the GPL isn't recorded: asked in [docs/handoff/NOTE_TO_XINBA.md](docs/handoff/NOTE_TO_XINBA.md). The BMPT is CC BY 4.0. For 31 of the 44 machines the files don't name the modeller |
| **depibon** | The Fort-Laser class model, `assets/beta/fort_laser/` | `ndiv-by-depibon-*.zip` | Sent to the author, 2026-12-24; happy for modders to reuse it, with credit |
| **moistbobo** | Some of the sound effects in `audio/sfx/` | In the general asset zips | Credited. Which files these are isn't recorded: ask moistbobo or the author |

CC0, public domain and MIT material (Quaternius, "Last Post", Godot) isn't in this table, because those terms can't be withdrawn. It is listed in [docs/handoff/ASSETS_AND_LICENCES.md](docs/handoff/ASSETS_AND_LICENCES.md).

## If someone withdraws
Do it promptly and don't argue. A message from the creator is enough.

1. **Take their zip off every release** on the Releases page. If their work is inside another zip (see the table), take that one down too and make it again without their files.
2. **Delete their files** from the project, and add their folder to `HELD_BACK` in `tools/public_snapshot.py` so they can't come back in the next packing.
3. For files in git (Xinba's scripts and data), a new commit doesn't remove the old copies. Rewrite the history or start the repository again from a clean copy.
4. **Remove what uses them** (next table), and stop offering game builds that contain them.
5. Change their row here to "withdrawn", with the date. Ask them whether they still want the credit.
6. Tell people who forked the project. You can't recall copies already downloaded; say so honestly.

| Without | What changes in the game |
|---|---|
| EXcaliburK117 | The most work. The F-4 is the default machine, so choose another first (the Type-89, style `k89`, is the project's own). The F-15, F-16, Type-94, J-16 and A-10 go too. Not tried yet |
| The F-15 only | It isn't offered |
| Giovanni Rossi | The guns aren't used by the game. The F-15 has the cockpit inside it, so it needs exporting again without it |
| Xinba | Switch the tech tree off for good, then remove its folders. See [docs/architecture/XINBA_MOD.md](docs/architecture/XINBA_MOD.md) |
| depibon | Take the `fort_laser` BETA out of the kinds list and any mission using it |
| moistbobo | Replace the sounds |

## The setting
Muv-Luv and its names belong to their rights holders, who have given no licence. If they ask for something to come down, take it down.
