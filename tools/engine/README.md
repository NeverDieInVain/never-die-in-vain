# The release engine

Exported builds run on our own build of Godot 4.7.2 (official tag, `ed1daf0`) with `ndiv-4.7.2.patch` on top.
The editor and runs from the project use the official Godot 4.7.2 as it is.

The optional [world upscaling build](../../native/upscaling/BUILDING.md) applies `world-upscaling.patch`
after `d3d12-small-buffers.patch`. It also needs the FidelityFX headers and local runtime staging.

## What the patch fixes

1. **Text drawn while the render thread is busy** (godot #122206, #126109). Godot gives the separate render thread the
   same picture of letters the main thread is still drawing into. It logs `p_image.is_null() || p_image->is_empty()`
   and can crash. A mission load draws a lot of new text. The patch gives the render thread its own copy.
2. **Memory damaged as the game closes** (godot PR #125562, in 4.9). A leaked mesh instance writes into freed memory at
   exit, in release engines only: exit code `0xC0000374` or `0xC0000005`. The patch is Godot's own fix.
3. **Scripts carrying on in the wrong thread** (found here 2026-12-13, crashed a mission load). With the separate render
   thread, that thread can pick up a background load while it waits. A frame drawn in the middle of one put its "frame
   drawn" call in the load's own queue, so everything after an `await RenderingServer.frame_post_draw` (the loading
   screen) ran on the render thread. The log says `Adding children to a node inside the SceneTree is only allowed from the
   main thread`, then the game crashes: here, at the load's first drawn frame, with the fleet's ships loading in the
   background (`ZoneFleet.request`). A test made for it did it about 20 times as often on DirectX 12 as on Vulkan. The
   patch sends what a drawn frame defers to the main thread's queue.

0.7.0 went out without 1 and 2, and 0.7.0 to 0.7.2 without 3. Drop each part of the patch once we move to a Godot
version that has it.

## DirectX 12

From 0.7.3 it's built with Direct3D 12 as well (`d3d12=yes`), for SETTINGS > GRAPHICS > RENDERER (`scripts/render_api.gd`):
some AMD cards crash inside AMD's Vulkan driver as a mission loads. DirectX 12 is the default in an exported build
(`project.godot`, `rendering_device/driver.template`); runs from the project stay on Vulkan.

It needs one file from Godot's own GitHub, `godot-nir-static-x86_64-msvc-release.zip` (release `25.3.1-3`, the version
`misc/scripts/install_d3d12_sdk_windows.py` names), unpacked into `C:/Claude Code/godot-src/d3d12-deps/mesa-x86_64-msvc`.
No Agility SDK: the game uses the Direct3D 12 that comes with Windows.

## Building it

Source (0.8.2: `godot-ndiv-mem`; 0.8.1: `godot-ndiv-radar`; 0.8.0: `godot-ndiv-matfree`; 0.7.12 and 0.7.13: `godot-ndiv-dx12`; 0.7.11: `godot-ndiv-guard`; all below): `C:/Claude Code/godot-src/godot-ndiv-d3d12` (branch `ndiv-4.7.2-d3d12`, the same source as `ndiv-4.7.2`).
`godot-ndiv` beside it is the build without Direct3D 12 that 0.7.1 and 0.7.2 used, `godot` the unpatched one 0.7.0 and
earlier used. From `godot-ndiv-d3d12`, in Git Bash (the key is read from its file, never typed or printed):

```bash
export SCRIPT_AES256_ENCRYPTION_KEY="$(cat "$NDIV_KEY_FILE")"
python -m SCons platform=windows target=template_release arch=x86_64 production=yes lto=none d3d12=yes use_pix=no accesskit=no "mesa_libs=C:/Claude Code/godot-src/d3d12-deps/mesa" -j12
unset SCRIPT_AES256_ENCRYPTION_KEY
```

About 25 s after a small change, 11 minutes from nothing. `export_presets.cfg` points at the result.

## Checking it

`tools/export_release.sh` runs six missions in the finished build and fails if the game crashes as it closes, or if the
text error or the wrong-thread one shows up with the separate render thread. It also checks that the game starts on DirectX 12 by itself, and runs a mission
on each of the two. Only a release engine shows the exit fault, so a run from the
project can't.

## From 0.7.11: a missing list no longer crashes the game

The Developer 2026-12-22: "yes, use it if the tests pass". `null-guard.patch`: 71e16aa, branch `ndiv-null-guard` in
`C:/Claude Code/godot-src/godot-ndiv-guard`, one commit on top of 45ba239 (the engine 0.7.10 shipped on, still in
`godot-ndiv-d3d12`, so 0.7.10 can be made again). Build it from that folder with the recipe above.

A release engine doesn't stop at a script error, so `var a: Array = d.get("x")` with no "x", or `obj.arr` with obj freed,
left a null (or anything) in a typed value, and the next `a.size()` or `for i in a` read a null pointer: the crash at
NDIV.exe+0x283BA03 in players' reports. Now it's taken as empty, and the log says where (the first 40 a session):
`NDIV: a Nil where a script needs a Array, taken as empty: <function>() at <script>:<line>`. The line is the function's
first. Look for that in reports: it names the script bug to fix. Not covered: maths on a missing number or vector.

Checked: a test pack of 10 such mistakes, all crashing the old engine, all surviving here; `a.size()` as fast; 0.7.10's
own files, seven missions twice headless, and TRAINING and THE SEAWALL in a window on DirectX 12 and Vulkan, exit code 0.

## From 0.7.12: DirectX 12 without enhanced barriers

The Developer 2026-12-25: yes, for 0.7.12. `dx12-guard.patch`: branch `ndiv-dx12-guard` in `C:/Claude Code/godot-src/godot-ndiv-dx12`,
one commit on top of 71e16aa (the engine 0.7.11 shipped on, still in `godot-ndiv-guard`). Build it from that folder with the recipe above.

A set of textures and buffers can be made against one shader and used with another, compatible one that has fewer bindings.
`command_uniform_set_prepare_for_use` then read past the end of that shader's list: a crash in the driver code (NDIV-6G, an
RX 6800 XT). Now a binding the shader doesn't have is passed over. Only drivers without enhanced barriers come this way, so a PC
that has them never runs it: the crash itself was not reproduced here, before or after.

## After 0.7.12: the patch pack

The Developer 2026-12-26: updates as a small pack beside a big one that stays the same. `patch-pack.patch`: 635e427, branch
`ndiv-patch-pack` in `C:/Claude Code/godot-src/godot-ndiv-patch`, one commit on top of 25d35a1 (0.7.12's engine, still in
`godot-ndiv-dx12`). Build it from that folder with the recipe above.

- `NDIV_patch.pck` beside `NDIV.pck` goes over it before the project settings, the scripts or anything else is read. The log says
  `PATCH PACK NDIV_patch.pck on NDIV.pck`. No patch there: the game starts as it always did. `--main-pack` ignores it.
- The patch's last 40 bytes are `NDIVBASE` and the ID of the pack it was made for (the pack's length and the start of its file
  list, hashed; nothing big is read at start). Another pack, or either file cut short: a message box, and the game doesn't start.
- The patch itself is Godot's own (`--export-patch`): whole files, and a list of the removed ones. Mods load after it, as before.
- `tools/patch_pack.py` makes, stamps and zips it, `tools/export_release.sh` runs that, `tools/patch_pack_test.py` checks the
  engine's part on a tiny project (15 s).
- The base is the pack `tools/release/patch_base.json` names, in `builds/base` (not in git; also in that release's zip). An
  export can't make the same pack again, so keep it.

## For 0.8.0: fast sound devices, and a damaged dictionary

The Developer 2026-12-26: "Both". `sound-dictionary.patch`: 103866c, branch `ndiv-sound` in `C:/Claude Code/godot-src/godot-ndiv-sound`,
one commit on top of 635e427 (the patch pack's engine, still in `godot-ndiv-patch`). Build it from that folder with the recipe above.

1. **A sound device above 48 kHz** (a player's at 192 kHz, NDIV-7K: the sound stuttered). Godot's IAudioClient3 can't convert, so the game
   mixed at the device's own rate, four times the work. Now it's mixed at 48 kHz (44.1 for 88.2 and 176.4) and Windows converts. The log says
   `NDIV: the sound device runs at 192000 Hz: mixed at 48000, Windows converts it.` If Windows won't: as before, and the log says that.
   At 48 kHz and below nothing changes.
2. **A dictionary two threads wrote at once** (NDIV-6G: probably; the cause isn't proven). Its count can go below zero, and `keys()` / `values()`
   then crashed. Now they give an empty list, and the log names the script: `NDIV: a damaged dictionary (count -1) used by <function>() at
   <script>:<line>` (the function's first line, 40 a session). Look for that in reports: it names the script to fix.

Checked with test builds that took 48 kHz as too fast and a count of 31337 as damaged: converted sound at the right speed, a refusal falls back,
the script named. The final build: built-in calls as fast, 0.7.13's own files, seven missions headless, and in a window on DirectX 12 and Vulkan,
exit code 0. Not tried: a real 96 or 192 kHz device.

## For 0.8.0: why the graphics card dropped out

The Developer 2026-12-26: "ok go ahead". `device-lost.patch`: 542daea, branch `ndiv-device-lost` in
`C:/Claude Code/godot-src/godot-ndiv-devicelost`, one commit on top of 103866c (still in `godot-ndiv-sound`). Build it from that folder
with the recipe above.

Intel Arc cards drop out mid-mission on DirectX 12, and every error after it only says the card is gone (0x887a0005). Now Windows' own
reason is logged once, first: `NDIV: device removed, Windows' reason 0x... (DEVICE_HUNG: ...). Noticed <doing what>, frame <n>.` Look for
that in reports. It stops no crash. DEVICE_HUNG, DEVICE_RESET or INVALID_CALL: look at what the game sends; DRIVER_INTERNAL_ERROR: the
driver. It doesn't say which draw did it (that is DRED, which costs frame time, so it's not on).

Checked: a test build that drops the card on purpose (the line comes first, once, and is in the next start's crash report); 0.7.13's own
files, seven missions headless, and HIVE BEACH: HORDE in a window on DirectX 12, exit code 0. On Vulkan in a window it closed badly twice in
19 runs (one crash, one hang, both after the mission had ended), the engine before it 0 in 17. The added code never runs on Vulkan, and both
engines log `finalize can only be called from the render thread` as they close: probably an older fault there, not proven.

## For 0.8.0: the render thread looping for good

The Developer 2026-12-29: "do B and C". `material-free.patch`: df8a9e6, branch `ndiv-matfree` in `C:/Claude Code/godot-src/godot-ndiv-matfree`,
one commit on top of 542daea (still in `godot-ndiv-devicelost`). Build it from that folder with the recipe above.

A material freed while it still waits for its update was taken off the engine's list without the list's lock, while a loading thread put
another on. The list broke, and the render thread went round it for ever: `p_elem->_root != this` and `p_elem->_root` over and over in the
log, the picture and the game stopped. Godot #125309, fixed upstream by PR #126394; it's in every 4.7.2 until then. With the render thread
SAFE it's much rarer.

Checked with a project of our own (threads making StandardMaterial3Ds, asking for their RIDs, setting a colour and dropping them, 400 a
frame, DirectX 12, 20 s): the engine before it froze in 6 of 12 runs with those two errors, this one in 0 of 12.

## After 0.8.0: the radar with FSR 2 / TAA, and a crash after the graphics card drops out

The Developer 2026-12-30: "assign agents to all". For 0.8.1 since the same day ("proceed with new engine"): `export_presets.cfg` and `tools/export_release.sh` point at it.
`multimesh-2d.patch`: ffca081, branch `ndiv-radar` in `C:/Claude Code/godot-src/godot-ndiv-radar`, one commit on top of df8a9e6 (0.8.0's
engine, still in `godot-ndiv-matfree`). Build it from that folder with the recipe above.

1. **An empty radar** (NDIV-9T). FSR 2 or TAA turned on in a mission makes Godot swap a MultiMesh's buffer for one twice the size, for
   motion vectors. The 2D drawing kept pointing at the old one: `Parameter "uniform_set" is null` in the log, and no BETA. Now it's pointed
   at the new one. A 2D-format MultiMesh isn't doubled any more either: 2D drawing only reads the first half, so it could show an older send.
   One drawn in 3D gets no motion vectors of its own; none was found in the game. `radar_plot.gd`'s own way round it (a new buffer each
   rebuild) works with this too.
2. **A crash after the card has dropped out** (NDIV.exe+0x23DB449). With the card gone a MultiMesh's buffer reads back empty, and the
   interpolation code wrote into it. Now those calls do nothing. It doesn't bring the card back.

Checked: the radar test's steps in a small project of our own, DirectX 12 and Vulkan: the engine before it lost the dot in 48 of 54 sends,
this one in none, with and without the script's way round. Test builds that drop the card on purpose (DirectX 12): the old code crashed both
ways tried, this one ran on. The calls are as fast. 0.8.0's own files, seven missions twice headless, exit code 0. Not tried: the game in a
window, AMD and Intel cards.

## From 0.8.2: less video memory on DirectX 12

The Developer 2026-12-16: "Yes, after 0.7.6", then no version switched to it; 2027-01-01, after a 4 GB card's reports: "Do both".
`d3d12-small-buffers.patch`: branch `ndiv-dx12-mem` in `C:/Claude Code/godot-src/godot-ndiv-mem`, one commit on top of ffca081 (0.8.1's
engine, still in `godot-ndiv-radar`). Build it from that folder with the recipe above. `export_presets.cfg` and `tools/export_release.sh`
point at it. (December's trial of the same patch: 51ccfe9, `godot-ndiv-d3d12mem`.)

Godot gives each DirectX 12 buffer a resource of its own, rounded up to 64 KB. THE SEAWALL has about 15,200 small ones: 80 MB of data in
952 MB. Now those up to 256 KB share 4 MB pages. Without enhanced barriers (an old Windows or driver) nothing changes, nor on Vulkan.

Measured 2027-01-01 on the RTX 4090, with the mission's leftovers let go too (scripts/mission_leftovers.gd), by Windows' count, old -> new:
- THE SEAWALL after LASERJAGD: 2,765 -> 1,806 MB. After five other maps: 3,154 -> 1,938 MB. The base after that: 3,004 -> 1,465 MB.
- bench_shiomi, 1080p LOW, this patch alone, three pairs: 495.9 / 503.7 / 487.0 -> 548.3 / 557.3 / 549.0 fps.
- A mission's build from the base, the second time: about 3 s longer (the leftovers). The first of a session: no longer.

Checked: 0.8.1's trial pack on it, six missions in a window (one on Vulkan), exit code 0, no script or thread errors. December's runs of
DirectX's own checker were clean; not run again. Not tried: a 4 GB card, AMD, Intel, VR.
