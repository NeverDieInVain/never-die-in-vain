<!-- Title: Conventional Commits, `type(scope): lowercase summary`.
     This repo is public. No keys, webhooks, player reports, save files or held-back assets
     (docs/handoff/ASSETS_AND_LICENCES.md), here or in anything linked from here.
     Delete any section that doesn't apply. -->

Fixes #

## Why

<!-- What the player, modder or contributor runs into. -->

## Cause

<!-- Bug fixes only. -->

## Changes

<!-- One line per file or system: what changed. -->

-

## Verification

<!-- What you ran and what it showed. For a fix, with and without it.
     For anything you can see, add screenshots or video, before and after.
     tools/quick_check.sh (add `full` for menu and debug scene boots)
     python tools/regress.py --since <commit>
     A headless run can't show visual bugs, stutter or render-thread faults. -->

## Limits

<!-- What you didn't test: co-op guest, VR, exported build, real audio. -->

## Before merging

<!-- Keep the lines that apply and tick them. -->

- [ ] Missions, routes, waves or waypoints follow `docs/MISSION_RULES.md`.
- [ ] RPCs, lounge messages or guest input follow `docs/architecture/NET_RULES.md`, and `NET_PROTOCOL` is bumped.
- [ ] A mirrored `swarm.gd` function is changed in `swarm_core.cpp` too, rebuilt and parity-tested.
- [ ] Added, removed or re-described scripts: `python tools/script_index.py` was run.
- [ ] New or changed models, textures or sounds: `python tools/assets.py put` was run, and `ASSET_MANIFEST.txt` and the `.import` files are committed.
- [ ] Third-party content is covered by `PERMISSIONS.md`.
