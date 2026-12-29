# Note to Xinba

Hi Xinba,

Thank you for the tech tree, and for saying it can be part of this repository. It's in `xinba/` and `scripts/xinba/`, credited to you.

Three questions:

1. **Your code's licence.** The game's own code is under the GNU GPL (version 3 or later). Your code runs as part of the same game, so we'd like it to be under the same licence. Is that OK? Until you say yes, LICENSE.txt says your code keeps its own terms, and people have to ask you before reusing it.
2. **Your models.** May other people reuse them, and on what terms?
3. **Who made them.** For 31 of the 44 machines, the files don't name the modeller. Can you tell us who made them, so they get credit?

One job for you, whenever you have time:

- **Four two-handed sword animations need replacing.** They were made from Mixamo motion capture, and Mixamo's terms don't let us hand the files out. The files are `2h_a`, `2h_b`, `2h_c` and `2h_fin` in `assets/anim/ground/`, plus their sources: `assets/anim/ground/src/raw/Great_Sword_*` and `assets/anim/mocap/great_sword_slash.json`. `tools/ground_sword_clips.py` shows how they were made. New clips need the same names and format. Best done before the repository goes public. The old files also need clearing out of the git history (they aren't in the zips).

If you ever want your work taken out, just say so. PERMISSIONS.md lists the steps.
