# Giovanni Rossi's assault cannons

Three TSF assault cannon models by **Giovanni Rossi**, used in this fan project. Credit him as
**Giovanni Rossi** (CREDITS.txt). Terms as the Developer has them: permission given to the Developer, credit as Giovanni Rossi
(2026-12-02); nothing more is on record here, so ask the Developer before using them anywhere else.

| Asset | Gun | From | Triangles (his / ours) |
|---|---|---|---|
| `assets/tsf/rossi/a97.glb` | A-97 ASSAULT CANNON (Soviet) | `Guns.zip` | 74,551 / 7,989 |
| `assets/tsf/rossi/amws21.glb` | AMWS-21 COMBAT SYSTEM (ROSSI) (US) | `Guns(1).zip` | 36,774 / 6,499 |
| `assets/tsf/rossi/ws16_rossi.glb` | WS-16 ASSAULT CANNON (ROSSI) (US, the F-4's) | `Guns(2).zip` | 35,824 / 6,496 |

The game's **`ws16c`** is EXcaliburK117's model, not this one (the Developer 2026-12-04: "use excalibur's as the ws16c, rossi's
keep under different name"): docs/excalibur_models.md. The game's issued AMWS-21 (`WeaponMeshes` "amws21",
`assets/tsf/v3/v3_amws21h.glb`) is the hand-built one; Rossi's `rossi/amws21.glb` is a second model of the same gun, not wired in. The Developer 2026-12-04: "sit beside it": both are kept, Rossi's shown as AMWS-21 COMBAT SYSTEM (ROSSI); it does not replace the hand-built one.

- Sources: `C:/Claude Code/Asset Packs Purchased/Nemo/` (outside the repo, read-only, never committed): raw Tinkercad OBJ
  exports, one fused shell each, one grey material, no UVs. (`Type XX.zip` there is a cockpit: not part of this.)
- Build: `blender -b -P tools/blender/rossi_guns.py -- --shots=recordings/rossi_guns`, then Godot `--import`. The script's header
  has the steps: weld, limited dissolve at 1 degree, collapse decimate to the target, sharp edges from 30 degrees; at most 0.6 cm
  off his surface at the machine's scale. Then the Type 87's bake (its palette by side-view regions: darker magazines, polymer
  grip and butt, bare steel barrels; AO, edge wear, grime), 1024 px albedo + roughness/metal.
- Frame, as the Type 87's (`tools/blender/t87_v2.py`): one mesh "rifle", rifle units (`MechModel.RIFLE_MESH_SCALE`), the barrel
  along -z, +y up, the grip's top centre on (0, 0.82, -0.2). All three at one scale (0.22 rifle units a Tinkercad unit), so they
  keep his sizes against each other: 11.61 / 10.91 / 12.09 units long (7.2 / 6.8 / 7.5 m; the Type 87 is 11.6).
- **Assets only so far**: not in `WeaponMeshes.TYPES` / `POINTS`, no hand boxes, no magazine or port points. The foremost muzzle
  of each (rifle units): a97 `Vector3(0, 0.54, -5.16)` (the big lower one), amws21 `Vector3(0, -0.23, -6.09)` (the lower barrel),
  ws16_rossi `Vector3(0.01, 0.75, -6.00)` (the big lower one).
- Previews: `recordings/rossi_guns/` (not in git).
