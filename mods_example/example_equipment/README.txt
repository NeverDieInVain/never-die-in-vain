Example: Type-92 Kai, Type 87 Carbine, Shotgun and HE, and a pauldron missile rack

Adds five items to the hangar's picks without touching the game's own:
  data/equipment/shields/t92_kai.json      a shield (the Type-92's model, 9 plates)
  data/equipment/guns/t87_carbine.json     a hand gun (the Type 87's model, its own stats, no 120 mm)
  data/equipment/guns/t87_shotgun.json     a shotgun (the same model): eight pellets a shot, its own reload, spares, kick,
                                           fire selector and sounds
  data/equipment/guns/t87_he.json          explosive shells (0.7.10): a "projectile" block, "kind": "explosive", a 9 m
                                           burst with falloff where each lands, its own tracer; a "pylon" block: it
                                           can ride a back pylon in the 87-P's place too (the hangar's PYLON rows)
  data/equipment/racks/msl_rack4.json      a pauldron missile rack (0.7.10): four homing missiles a shoulder, two a salvo
                                           (the RACK SALVO key, ` by default), refilled only in a RELOADING FRAME. Hold
                                           the key to lock on, let go to fire a missile at each lock. Every number of the
                                           missile system is in it, each at the game's default (its "lock" block and
                                           its "projectile"): change any to tune it
  mod_assets/example_equipment/*.tscn      the rack and its missile, built from Godot's primitive meshes in a text scene
                                           (no import, no Blender); the rack's four missiles are named Missile1 ..
                                           Missile4, so each is hidden as it goes and shown again at a refill
  patches/example_equipment/data/tsf_stats/f4.json
                                           turns the rack slot on for the F-4: "pauldron_mounts", where each rack hangs
                                           on its shoulder's pivot (a machine without mounts has no rack slot)

A new file at a new path ADDS an item; the file name is its id. See MODDING.txt "Adding equipment",
"Projectiles, missiles and racks" and "Missiles: arm, lock-on and salvo".
Build: python tools/make_mod_zip.py mods_example/example_equipment
