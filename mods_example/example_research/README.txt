Example: Research Tree

A small research tree with two currencies, and one hand gun that stays out of the hangar until it's researched:
  data/research/example_rnd.json            the tree: EXAMPLE R&D. Two currencies, COMBAT DATA (CD) and SPECIMENS (SP),
                                            what each sortie pays in them, and two nodes: FIELD ANALYSIS, then CARBINE REFIT
  data/equipment/guns/ex_t87_compact.json   a hand gun (the Type 87's model) with "requires_tech": "ex_carbine": the
                                            hangar offers it once CARBINE REFIT is researched

Tick it in MODS and restart. Fly a sortie: the debrief shows what it paid ("EXAMPLE R&D:  +26 CD  +10 SP"). Spend the points
on TSF-NET's RESEARCH page (the lounge's terminal). Points and research belong to your account, not to one pilot.
See MODDING.txt "Research trees".
Build: python tools/make_mod_zip.py mods_example/example_research
