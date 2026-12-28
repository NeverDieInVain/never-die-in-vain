#!/bin/bash
# The generic "being eaten" vocal pool (not any character's voice): ElevenLabs sound generation
# (tools/sfx_gen.mjs) into sound-inbox/sfx_gen/, then tools/sfx_deaths.py levels them into
# audio/sfx/eaten_m_*.ogg / eaten_f_*.ogg (screams of horror) and gurgle_m_* / gurgle_f_* (the
# choking, gargling end). Run from the repo root. Paid credits (the Developer: fine).
set -e
node tools/sfx_gen.mjs vox_eaten_m 3.5 "A young man screaming in absolute horror and agony as a monster eats him alive, raw shrieking terrified screams, desperate, voice cracking, no words, close mic" 6
node tools/sfx_gen.mjs vox_eaten_f 3.5 "A young woman screaming in absolute horror and agony as a monster eats her alive, raw shrieking terrified screams, desperate, voice cracking, no words, close mic" 6
node tools/sfx_gen.mjs vox_gurgle_m 2.5 "A man's scream choking off into wet gurgling and gagging as he is bitten and swallowed, blood in the throat, horrible bleeurgh, close mic, no words" 4
node tools/sfx_gen.mjs vox_gurgle_f 2.5 "A woman's scream choking off into wet gurgling and gagging as she is bitten and swallowed, blood in the throat, horrible bleeurgh, close mic, no words" 4
node tools/sfx_gen.mjs soldier_chew 2.0 "A large creature's wet heavy chewing and crunching bites, bone crunch, slurping, inside a small metal cockpit, close" 3
node tools/sfx_gen.mjs hatch_strain 2.5 "A heavy steel hatch frame straining and groaning as something huge forces its body through, creaking bending metal, scraping flesh against steel" 2
