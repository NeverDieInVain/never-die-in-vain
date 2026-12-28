Example: Patch Files

Changes two of the game's data files without carrying either whole:
  patches/example_patch/data/equipment/guns/amws21.json   the AMWS-21's damage a round set to 1.8 (the Type 87's is 1.5
                                                          in most loadouts); every other key of the gun stays the game's
  patches/example_patch/data/wardrobe.json                one more hat at the COMMISSARY (the boonie's model), added to
                                                          the catalogue's "items" list by its id

A patch lists only the keys it changes and goes under patches/<the mod's id>/, at the data file's own path. Other mods can
patch the same files: every patch is laid on in the MODS load order. See MODDING.txt "Patch files".
Build: python tools/make_mod_zip.py mods_example/example_patch
