Example: Big BETA

THE BIG BETA ARE PROTOTYPES FOR MODDERS TO BUILD ON, not finished enemies. Copy one, change its numbers, and make it yours.

Adds three big BETA made from the game's prototypes, and a custom mission with all three:
  patches/example_big_beta/data/beta_big.json   under "big":
      example_burrower   from the tunneler: smaller, weaker, and lets fewer BETA out, but quicker
      example_whipper    from the spitter: never spits, walks faster, and its whip reaches further
      example_fogger     from the artillery: its shells leave smoke in place of gas, and do less damage
  data/operations/example_big_beta.json         CUSTOM MISSIONS > EXAMPLE: BIG BETA
  mod.json "missions"                           its own tab on the mission board, and an entry on the main menu

"from" copies one of the game's whole, then your own numbers go over it. Everyone in a multiplayer room needs the mod.
See MODDING.txt "Big BETA".
Build: python tools/make_mod_zip.py mods_example/example_big_beta
