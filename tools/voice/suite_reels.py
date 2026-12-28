"""Listening reels for a suite (tools/voice/suite.mjs): one MP3 reel per situation, the same groups as the barks PDF
(voice/pool_barks_female.pdf), a soft beep before each line, plus reels/index.txt (reel -> line order, Japanese,
English) so a take can be found from its place in the reel.
    python tools/voice/suite_reels.py <suite_dir>"""
import json
import os
import subprocess
import sys

import numpy as np
from scipy.io import wavfile

GROUPS = [
    ("01_contact", ["contact", "engage", "in_sight", "close", "through", "inside", "proceed", "more", "destroyers", "destroyer", "grappler", "warning", "x_surround", "fort_knees", "bombers", "lasered", "plateau", "wrecks", "bridge"]),
    ("02_kills_battle_cries", ["kill", "fury", "sl_kd_strike", "sl_kd_grind"]),
    ("03_damage_trouble", ["c_hit", "hit", "bump", "downed", "x_jump", "jam", "ammo", "c_ammo", "fuel", "c_fuel", "kp_low", "kp_fuel", "c_exposure", "c_latched", "onme", "latched_clear", "c_scrape", "c_descend", "c_short", "c_phit", "c_pammo"]),
    ("04_panic_death", ["panic", "shock", "breach_plea", "breached", "eaten", "bite_scream", "sd", "sd_abort", "eject", "bail", "c_downed", "scare"]),
    ("05_grief_losses", ["grief", "c_grief", "n_grief", "wingdown", "wd_clean", "wd_named", "wd_loss", "wd_withdraw", "loss", "n_react_dead", "n_react_down", "n_react_hit", "n_react_panic", "n_react_sd", "n_react_eject"]),
    ("06_talking_to_wing", ["ack", "ack_free", "ack_hold", "weapons_hold", "chaff_out", "chaff_ack", "thanks", "c_respond", "c_holdon", "c_soundoff", "c_back", "c_fire", "c_cover", "n_behind", "n_cover", "n_slow", "n_stop", "n_nice", "n_alive", "n_wing", "n_promise", "n_fuel", "reply_on", "reply_shut", "reply_alive", "reply_jinx", "protest", "divert", "escort", "escort_kids", "pullout"]),
    ("07_sd_orders", ["sl_launch", "sl_move", "sl_search", "sl_hold", "sl_joker", "sl_bingo", "sl_winchester", "sl_recall", "sl_team", "sl_gonow", "sl_clear", "sl_lzg_3", "sl_lzg_2", "sl_lzg_1"]),
    ("08_quiet_going_home", ["lull", "quiet", "relief", "home", "tired", "humour", "humour_reply", "gripe", "n_quiet", "n_drinks", "n_food", "n_scared", "n_locker", "ow_lull", "ow_good", "ow_we_did", "ow_loss", "ow_you_did", "wake", "intro_lead", "intro_nerves", "intro_sky", "intro_dirt"]),
]

d = sys.argv[1]
meta = json.load(open(os.path.join(d, "suite.json"), encoding="utf8"))
os.makedirs(os.path.join(d, "reels"), exist_ok=True)
t = np.arange(2400) / 24000
beep = 0.2 * np.sin(2 * np.pi * 880 * t) * np.hanning(len(t))
gap = np.zeros(int(24000 * 0.7), np.float32)
used = set()
groups = []
for name, pre in GROUPS:
    ks = [k for p in pre for k in meta if k.split(".")[0] == p and k not in used]
    used.update(ks)
    groups.append((name, ks))
groups.append(("09_other", [k for k in meta if k not in used and not k.startswith("bt_")]))
groups.append(("10_lull_banter", [k for k in meta if k.startswith("bt_")]))
index = []
for name, ks in groups:
    parts = []
    index.append(f"== {name}.wav ({len(ks)} lines)")
    for i, k in enumerate(ks, 1):
        f = os.path.join(d, f"{k}.wav")
        if not os.path.exists(f):
            continue
        sr, x = wavfile.read(f)
        parts += [beep, gap[:3000], x.astype(np.float32) / 32768, gap]
        index.append(f"{i:3d}  {k:18s} {meta[k]['text']}  |  {meta[k].get('en', '')}")
    if parts:
        r = np.concatenate(parts)
        w = os.path.join(d, "reels", f"{name}.wav")
        wavfile.write(w, 24000, (np.clip(r, -1, 1) * 32767).astype(np.int16))
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", w, "-b:a", "160k", w[:-4] + ".mp3"], check=True)
        os.remove(w)  # (the line wavs are the source; the reels are for listening)
    index.append("")
open(os.path.join(d, "reels", "index.txt"), "w", encoding="utf8").write("\n".join(index))
print(len(groups), "reels")
