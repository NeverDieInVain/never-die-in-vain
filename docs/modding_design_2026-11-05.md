# Modding: asset mods (design, 2026-11-05)

**The base is built (2026-12-04): see docs/MODDING.md.** It does section 1 (zip mods with mod.json, loaded with
load_resource_pack before the first model; .zip only, no folders or .pck) and section 2 (the MODS page), with no
scripts allowed. Not built yet: merging data fragments (a mod's file replaces the whole file), the kit (3), the checker
(4), the preview scene (5) and mod sharing (7). Unlike section 6 below, the built system lets mods change data files
too, so in multiplayer everyone should run the same mods.

The rest of this file is the original plan. This is the plan for the Developer's idea: "packaging the TSF skeleton and model for someone to
remodel, the chibi models etc, basically if people want to fix any jank they can, then their published mod can be
used by others", including clothing: "people can fix in game jackets etc themselves, make new ones".

Scope for now: **asset mods**, i.e. models, textures, clothing and new wardrobe items. Script mods, which run their
own code, are out of scope. GDScript has no sandbox, so a script mod could do anything on the player's PC.

## 1. How a mod plugs in

- A mod is a folder, or a `.zip` / `.pck`, in `user://mods/<mod_id>/` with a `mod.json`:
  ```json
  {"id": "better_bomber", "name": "Better Bomber Jacket", "version": "1.2.0", "author": "...",
   "game": ">=0.7", "kind": "asset", "replaces": ["assets/pilots/set4/jacket/..."], "adds": ["wardrobe"]}
  ```
- At start-up, the game mounts every enabled mod with `ProjectSettings.load_resource_pack`, in load order. A mod's
  file at the same `res://` path as ours wins over ours, which is how a fix replaces an existing model.
- New items add entries without replacing anything. A mod's `data/wardrobe.json` fragment is **merged** into ours by
  `id`. It never replaces the whole file, so two clothing mods can stack.
- The encrypted game PCK doesn't block this. Mod packs load beside it.
- Mods load before the first model is used: at boot, before the menu.

## 2. Mods page (main menu)

- Lists every installed mod with its name, version and author.
- Lets the player turn each mod on or off and change the load order (the bottom one wins).
- Shows the checker's result for each mod (see 4).
- Has an "Open mods folder" button.
- A broken mod is skipped with a warning and never crashes the game. If the mod's file fails to load, the game falls
  back to our own file.

## 3. The kit (what we hand modders)

A `NDIV_ModKit` download, built by a tool script so it never goes stale.

### TSF (Type-89 "k89")
- A clean, flattened `.blend` of the current model. Our build scripts (`k89_*.py`) are not part of the kit: modders
  edit the finished plates.
- The plates come in their pieces, as `assets/tsf/k89/*.glb` uses them: torso, jump units, pintles, pod, shield,
  knife, salute hand.
- Every piece keeps its pivot. Pieces hang off the shared TSF skeleton.
- **Spec:**
  - scale and forward axis;
  - bone and attachment names (cockpit hatch, pylons, pintles, jump-unit nozzles);
  - which material slots take livery colours, and where decals sit;
  - a triangle budget for each piece, set by the low-end target.
- **Rules:** keep the skeleton and the names. Shapes and plates can be changed freely.

### Pilots (set 4, rigged 3D)
- **Base bodies:** the rigged male and female A-pose figures, with the skeleton (`joints_male.json` and the female
  version).
- **Finger chains and grip poses:** `Grip_open/fist/can/mug/pinch`, used for holding props and the cockpit gestures.
- **Pet bodies** (frog, dog): on the male base proportions, so male clothing fits them.
- **Spec:**
  - height (female 1.65 m; the male base's own height);
  - bone names;
  - triangle budget (about 15–18k for a body);
  - texture size.

### Clothing (the main use)
- **Templates:** for every wearable slot, a `.blend` with the base bodies already in the hardsuit and in the casual
  outfit, so a modder models the item straight onto them.
  - Wearable slots, from `data/wardrobe.json`: jacket, headwear, eyewear, accessory.
  - **Jackets:** one version for the hardsuit and one for casual, the same rule we follow (see
    `docs/art/pilots/JACKET_PIPELINE.md`). A mod can ship either version or both. The wardrobe greys out whichever
    is missing.
  - **Hats:** bind to the Head bone. Hats are rigid pieces, not skinned.
  - **Glasses:** bind to the Head bone, with the anchor points used by `glasses_build.py`.
- **Fit rules:**
  - Keep the clothing a few mm off the body at rest; we use 6 mm at the sleeves.
  - Skin the clothing to the same bones as the body under it, copying the body's weights.
  - Never leave body skin inside a sleeve: it pokes through when the arm bends. The base body under a jacket is
    hidden or tucked, as in our pipeline.
- **Wardrobe entry:**
  ```json
  {"id": "mod_better_bomber", "name": "Bomber Jacket (fixed)", "slot": "jacket", "tier": "C",
   "desc": "...", "model": "res://mods/better_bomber/bomber_hs.glb", "model_casual": "res://mods/better_bomber/bomber_cas.glb"}
  ```
  - New items land in the wardrobe as unlocked for the player. Mods never touch the reward rolls, so a mod can't
    hand out or skip rewards.
  - A fix to one of our jackets doesn't need an entry: it replaces our file at the same path.

### Blender add-on
- Adds an "Export for NDIV" button with the right glTF settings: scale, axis, the skin and weights, the textures
  padded.
- Runs the checker before writing, so the common "sideways and 100x too big" problem never ships.

## 4. Checker

The same checks run in the Blender add-on and in-game on the Mods page:
- the bones and names are present;
- the scale and height are within tolerance;
- the triangle and texture budgets are met (shown as a warning, not a block, but listed on the Mods page);
- the materials are present and the textures load;
- clothing: skin points poking through at the rest pose and at a few test poses (the push-round check we already
  use on jackets).

## 5. Preview scene for modders

- An in-game viewer, run from the Mods page, built on the preview scenes we already have.
- **TSF:** front / side / back, walk, run, the jump pose and the cockpit open.
- **Pilot:** front / side / back, standing and seated, the grips, and the jacket on the hardsuit and on casual.
- Has a "Reload" button: re-export from Blender, press Reload, see the change without restarting the game.

## 6. Multiplayer

- Asset mods are **client-side only**. You see your own mods; other players see theirs.
- No mod matching is needed to join, so asset mods never block co-op.
- A modded wardrobe item someone else doesn't have shows as our nearest stock item in that slot, or nothing.
- No gameplay data in asset mods: hitboxes, speeds and damage stay ours.

## 7. Sharing and terms

- **Hosting:** mod.io (free, has an in-game browser API, works for non-Steam games), Nexus Mods or itch.io. Pick one
  when we build it.
- **Terms:** match the game's. Mods are free only: no paid mods, no donations tied to NDIV. They carry the fan-game
  disclaimer and no ripped commercial assets. The terms are swappable if a licence ever happens (see the IP policy).

## 8. What to do now so this is cheap later

- Keep the model paths stable, and keep the wardrobe, liveries and model choices in data files, not code.
- Give every swappable model a fallback, so a missing or broken file never crashes the game.
- When a new clothing piece goes through the pipeline, save its finished rigged `.blend`. That is the kit file.
