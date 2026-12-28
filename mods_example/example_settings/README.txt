Example: Settings

A mod with two on/off switches on SETTINGS > MOD SETTINGS. mod.json lists them under "settings"; what each one switches on
is in options/<its id>/, laid out like the mod itself:
  options/hard_rounds/patches/example_settings/data/equipment/guns/amws21.json   the AMWS-21's damage a round (on at first)
  options/cheap_hats/patches/example_settings/data/wardrobe.json                 the boonie hat's price (off at first)

On: those files go in as if they sat in the mod without the options/<id>/ in front. Off: they're left out. The player
restarts the game after a change. See MODDING.txt "A mod's own settings".
Build: python tools/make_mod_zip.py mods_example/example_settings
