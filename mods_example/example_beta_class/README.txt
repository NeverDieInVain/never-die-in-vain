Example: New BETA Classes

Adds two BETA classes beside the game's own, and a custom mission that uses them:
  patches/example_beta_class/data/beta_kinds.json   the classes, under "classes":
      example_runner   based on the Tank-class: smaller, quicker, weaker, always out in front, never flinches
      example_bulwark    based on the Grappler-class: bigger, slower, tougher, hits harder, its front turns rifle rounds
  data/operations/example_beta_class.json           CUSTOM MISSIONS > EXAMPLE: NEW BETA CLASSES

A class takes everything it doesn't name from its base: model, attack, behaviour, hit points, armour. The game's own classes
stay as they are. Everyone in a multiplayer room needs the mod. See MODDING.txt "New BETA classes".
Build: python tools/make_mod_zip.py mods_example/example_beta_class
