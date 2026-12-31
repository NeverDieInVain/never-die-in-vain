# Assets and licences

**The project's licence covers only what its author made:** the code (GNU GPL, version 3 or later) and the original writing, art and sound (CC BY-NC 4.0: free with credit, not to sell). `LICENSE.txt` has the terms. It can't license other people's work or the Muv-Luv setting. Check this page before reusing anything elsewhere.

## The setting
TSF, BETA and related names belong to the Muv-Luv rights holders. This is an unofficial fan game with no licence from them. Keep it free, keep the disclaimer, and comply promptly if they ask for something to come down. The franchise terms are meant to be replaceable if the game ever needs its own identity.

## Third-party work in the game
Every creator's permission can be withdrawn. Who, which files and what to do: [PERMISSIONS.md](../../PERMISSIONS.md).

| What | By | Terms on record |
|---|---|---|
| Most TSF models: F-4, F-16 stand-in, Type-94 and others (`assets/tsf/`) | EXcaliburK117 | Written permission of 2026-11-12 for his released Sketchfab models: free to use with credit and a link to his page. The Type-94 is CC-BY 4.0 |
| Xinba's tech tree: scripts, data, models, art (`xinba/`, `scripts/xinba/`) | Xinba, and the makers of its models | Agreed for inclusion in the game. 12 models are EXcaliburK117's and the BMPT states CC BY 4.0. **For the other 31 the files don't show who made them or on what terms** |
| Three guns (`assets/tsf/rossi/`) and the F-15's cockpit | Giovanni Rossi | Permission given to the author, 2026-12-02, with credit |
| Fort-Laser class model (`assets/beta/fort_laser/`) | depibon | Sent to the author; modders may reuse it, with credit |
| Some sound effects | moistbobo | Credited; no written terms in the repo |
| Characters, guns, animation library (`assets/quaternius/`) | Quaternius | CC0 |
| "Last Post" (`audio/music/last_post.ogg`) | U.S. Marine Band | Public domain |
| Godot Engine | Godot contributors | MIT |

Keep every credit in `CREDITS.txt`.

## Made with AI tools
Many pictures, models, voice lines and music tracks were generated with commercial services (OpenAI image models, Meshy, ElevenLabs, Google Lyria and others) and then edited. Each service has its own terms for the output, and in some countries generated work may have no copyright. The repo has no record of the source of every music track, so check one before using it outside this game.

## Not in the public repo
These are in the released game but held back here. They come from shops and services whose terms let you use them in a game but not hand out the files, and no creator's permission changes that. The game runs without them.

| Held back | Why | Without it |
|---|---|---|
| `assets/vehicles/` | From a bought asset pack | No parked cars, no city traffic |
| `assets/sidearms/` | From a bought asset pack | Pistols work but have no model |
| `assets/anim/dance/` | Made from Mixamo motion capture, which may not be passed on as files | No dances, and no sprint animation in the base |

Also left out:
- Pictures that are, or show, someone else's work: official Muv-Luv art, reference photos, pictures of bought packs.
- Private chats with AI tools (`docs/gpt/`, `docs/rooms/`).
- The scanner for players' mods (`tools/mod_review/`): publishing it would show what it looks for.
- Raw inputs, builds and the git history.

Old models, retired files and progress pictures are in the `ndiv-extras-*` zips. The game doesn't need them.

## Three things to know about
- **Sound effects:** `tools/make_modkit.py` records that most of the game's sound effects contain pieces made with ElevenLabs' sound effects tool, and that its terms (read 2026-12-16) don't allow handing those out as loose audio files. The asset zips hold them as loose files. The author decided to keep them in (2026-12-29).
- **Old VRoid pilot models:** `ndiv-vroid-01.zip` holds a few unused pilots made from VRoid characters. Where those characters came from isn't recorded. They are in for now; delete that one zip to take them down.
- **Two-handed sword moves:** `assets/anim/ground/2h_a`, `2h_b`, `2h_c` and `2h_fin`, their sources `assets/anim/ground/src/raw/Great_Sword_*`, and `assets/anim/mocap/great_sword_slash.json` were made from Mixamo motion capture (`tools/ground_sword_clips.py`). The one-handed cuts come from Quaternius (CC0); the guards, steps and thrusts are our own.

If you get permission for one of these, add the files, take the entry out of `HELD_BACK` in `tools/public_snapshot.py`, and record the terms here.

## Adding assets
Record who made it, where it came from and its licence on this page in the same change. If you can't, don't add it.

Binary assets are ignored by git and shipped as zips on the Releases page. [ASSET_SYNC.md](ASSET_SYNC.md) has every command. To add or change one:
1. Tell the others which model or sound you're working on: two people's changes to one can't be merged.
2. Put the file in place and open the project in Godot once, so that it gets its `.import` file.
3. `python tools/assets.py put` lists what you added or changed, asks, uploads it in a new zip and updates `ASSET_MANIFEST.txt`. Name a file or folder after `put` to send only that.
4. Commit `ASSET_MANIFEST.txt` and the `.import` files with your code, and open the pull request. Whoever checks it out runs `python tools/assets.py get`.

Uploading needs write access to the repository. Without it, open the pull request with the code, link the files in it, and someone with access can upload them. A zip that is up is never replaced or deleted, except to take someone's work down ([PERMISSIONS.md](../../PERMISSIONS.md)): older commits still need it.
