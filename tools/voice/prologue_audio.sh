#!/bin/sh
# FIREFLIES prologue: every take this rework added or re-recorded, in one go (ElevenLabs credits needed).
# Skips what exists unless FORCE=1. Picks that were chosen by seed (salt) and their post-processing are
# redone only with FORCE=1 (they exist already); the rest are each line's default seed. From the project root:
#   sh tools/voice/prologue_audio.sh            (missing takes only)
#   FORCE=1 sh tools/voice/prologue_audio.sh    (everything again)
set -e
F=""
[ "$FORCE" = "1" ] && F="--force"
# Kirishima (FIREFLIES' and Tutorial 2's premade Hotaru-4): every player line, his voice (persona h4).
node tools/voice/lines.mjs $F --persona h4
# His last words (salt 4) and LIEUTENANT!! (salt 3): the Gemini picks.
[ "$FORCE" = "1" ] && node tools/voice/lines.mjs --force --persona h4 --salt 4 st_me_end
[ "$FORCE" = "1" ] && node tools/voice/lines.mjs --force --persona h4 --salt 3 st_me_lt
# The squad, HQ, the depot's quartermaster (DP), CP, Kurenai: the new and reworded FIREFLIES lines.
node tools/voice/lines.mjs $F st_s3_bet st_s6_brother st_s1_brother st_s1_shutup st_s1_dinner st_hq_starve st_s1_coverall \
  st_dp_hello st_dp_spark st_dp_guns st_dp_north st_dp_last st_s5_push1 st_s5_push2 st_s5_push3 st_s5_form_a st_s5_form_b \
  st_s5_slave_warn st_s5_slave st_s5_slave_off st_s2_leak st_s2_notenough st_s5_allland st_s2_no st_s5_jumps st_s1_cantreach \
  st_s5_cantreach st_s2_four st_s1_eject st_s5_eject st_s5_live st_s2_leave st_s3_n20 st_s3_n50 st_s2_grief4 st_s5_grief4 \
  st_cp_respond st_ku_farm st_ku_late st_cp_rtb st_hq_return st_s1_climbnow
# (st_s1_climbnow and pa_fu_kuze carry "settings": stability 0.5 in their data: Tachibana's and Kuze's
# voices held steady. pa_fu_kuze names the dead: re-measure the funeral's NAME_MARKS after a re-record,
# python tools/voice/segments.py audio/lounge/pa/pa_fu_kuze.wav 0.3 -12.)
# The calls (callsign clips + a generated body).
node tools/voice/callsigns.mjs bodies $F st_cp_contact2 st_s1_look st_hq_deny1 st_hq_deny2 st_hq_order st_cp_scramble st_s5_order
# Kurosawa: KAEDE (salt 26, then the mic-overload tear), the berserk lines (salts 2 and 1).
[ "$FORCE" = "1" ] && node tools/voice/lines.mjs --force --salt 26 st_s5_kaede
[ "$FORCE" = "1" ] && python tools/voice/tear.py audio/radio/st_s5_kaede.wav audio/radio/st_s5_kaede.wav
[ "$FORCE" = "1" ] && node tools/voice/lines.mjs --force --salt 2 st_s5_rage2
[ "$FORCE" = "1" ] && node tools/voice/lines.mjs --force --salt 1 st_s5_rage_end
# The funeral: Col. Kuze on the base PA (the lounge PA chain); the honour guard's sergeant recorded
# dry (UTE 3: salt 6), then put out in the open air (no mic: tools/voice/outdoors.py).
node tools/voice/pa.mjs $F pa_fu_kuze
node tools/voice/lines.mjs $F st_fu_kamae st_fu_ute1 st_fu_ute2
[ "$FORCE" = "1" ] && node tools/voice/lines.mjs --force --salt 6 st_fu_ute3
[ "$FORCE" = "1" ] && for f in st_fu_kamae st_fu_ute1 st_fu_ute2 st_fu_ute3; do python tools/voice/outdoors.py audio/radio/$f.wav audio/radio/$f.wav; done
# Tachibana's two new briefing steps; Tutorial 2's two teases (his name).
node tools/voice/briefing.mjs $F fb6 fb7
node tools/voice/lines.mjs $F tu2_s3_tease tu2_s2_tease
# Story Mission 2: Hayabusa and Kurenai, reworded (Zero-4 is a new pilot, not a FIREFLIES survivor).
node tools/voice/lines.mjs $F st_ml_03_four st_ml_ku_tachibana
