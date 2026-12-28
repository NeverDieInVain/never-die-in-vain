"""Builds tools/trailer/cut_v12.json from cut_v11.json (docs/trailer_plan_v12.md), the Developer's notes on v11 ("very kino
now, few fixes"); v11's beat grid, length, radio and title kept, except:
1. Before the drop no swarm: the flying stays, the BETA herd only arrives after the drop. The pre-drop herd shots
   (noechase 0:42, noetop 0:44, noefp 1:02, ddtown 1:04, the lone ace and the charging line 1:09-1:12) swapped for
   flying over Kitayama / Asagiri with no BETA (kita*, asa*); the herd shots moved into the montage after the drop
   in place of repeats (bntfp, flipchase, fliptop, guns4fp).
2. 02's laser death (0:47.65) re-shot from the side (lasedx2): the beam, the fireball round the machine, the hulk
   falling; 01 lased behind it.
3. The drop: 全機、撃てぇぇぇーーっ！ screamed in Japanese, subtitled "ALL UNITS - OPEN FIIIIRE!" (scream_v12_ja*.json
   auditions, QC'd), the held vowel landing on the drop;
   Kurenai's "Here they come!" moved earlier to clear it.
4. Re-shot with the current assets (found first in the v12 captures folder, same names / in-points): the infantry v2
   (ljtrenchguns, allyhow's crew) and v6's k89 exteriors (weavelow, lineshld, brguard, ringlow, ringorbit, bladeace,
   bladeside, bladeorder, dfront). The sea shots wait on the water upgrade (docs/trailer_plan_v12.md).
5. The dual-sword 360 spin (tr12_spin) after the drop, two beats.
6. The Fort-class death: Overpowered faded less (down to MUSIC_FLOOR dB, held under the death to the hard cut) instead
   of out; --fortmix v11 writes cut_v12_fortv11.json with v11's fade-out (the alternate).
Run from the repo root: python tools/trailer/build_cut_v12.py [--fortmix v11] [--scream <wav> --onset <s>] [--out <json>]"""
import json
import sys

R = "tools/trailer/"
args = sys.argv[1:]
opt = lambda k, d=None: args[args.index(k) + 1] if k in args else d
v11 = json.load(open(R + "cut_v11.json", encoding="utf8"))
cuts = [list(c) for c in v11["cuts"]]
cuts = [c[:4] + [dict(c[4])] if c[0] == "shot" else c for c in cuts]

# index in v11's cut list (its shot list's # minus 1) -> (capture, in-point s, opts or None to keep v11's)
SWAP = {
    # 1. before the drop: flying, no swarm
    17: ("kitalow", 4.2, {}),         # noechase -> low under the wing over Kamiyama
    18: ("kitatop", 3.0, {}),         # noetop -> top-down over the paddies
    28: ("kitafp", 3.0, {}),          # noefp -> from the seat at NOE, the wing ahead, no BETA
    29: ("asashld", 5.2, {}),         # ddtown -> over the shoulder across Asagiri
    32: ("kitatele", 3.0, {}),        # lonelow2 -> long lens, the wing low over the fields
    33: ("asalow", 6.0, {}),          # loneside -> low under the Royal Guard over the town
    # 2. 02's laser death, from the side: the fireball reads
    19: ("lasedx2", 10.1, {}),
    # 1. the herd shots after the drop (re-made), in place of repeats
    49: ("loneside", 9.7, {}),        # flipchase (half beat) -> the lone ace's two blades, the Destroyer line
    60: ("noefp", 5.0, {"zoom": 1.08, "zy": 0.9}),  # bntfp -> from the seat into the herd
    68: ("noechase", 4.0, {}),        # flipchase -> low over the herd
    72: ("noetop", 4.4, {}),          # fliptop -> the wing over the herd, top-down
    77: ("ddtown", 8.8, {}),          # guns4fp (its second use) -> the Destroyer pack down Minato's streets
    # 5. the dual-sword 360 spin: two beats (86 flipsh + 87 gunfp)
    86: ("spinorbit", 3.7, {}),     # (spinorbit try 1: the 360 at 3.9-4.9 s, both blades round through the Tank-class)
}
SPIN_AT = 86  # the spin runs on over the next piece's beat (87 removed)

for i, (cap, t, o) in SWAP.items():
    c = cuts[i]
    assert c[0] == "shot", (i, c)
    c[1], c[2] = cap, float(t)
    if o is not None:
        keep = {k: v for k, v in c[4].items() if k in ("flash", "fadein", "fadeout")}
        keep.update(o)
        c[4] = keep
cuts[SPIN_AT][3] = cuts[SPIN_AT + 1][3]
del cuts[SPIN_AT + 1]

# 3. the scream on the drop: the file starts so its held "fire" begins on the drop
DROP = 75.391
radio = [dict(r) for r in v11["radio"]]
subs = [list(s) for s in v11["subs"]]
duck = list(v11.get("duck", []))
# (in Japanese, as every radio line is (the Developer: "why was ALL UNITS OPEN FIRE done in English when literally no
# other line is in English?"): 全機、撃てぇぇぇーーっ！, Ace (Designed), scream_v12_ja2.json ute_k take 6)
scream = opt("--scream", "audio/trailer/radio/scream_v12_ja_ace.wav")
onset = float(opt("--onset", "1.34"))  # (its held "uteee" vowel starts 1.34 s into the file: scream_trim.py)
SCREAM_GAIN = float(opt("--scream-gain", "7"))
for r in radio:
    if r["file"].endswith("st_cw_ku_intercept.wav"):
        r["at"] = 67.8  # (was 69.9: it ran to 75.2, over the scream; now it's done by 73.1)
for s in subs:
    if s[2].startswith('"Here they come!'):
        s[0] = 67.9
por = next(c for c in cuts if c[0] == "portraits")
faces = por[2]["faces"]
ace = next(f for f in faces if f[2] == "ACE")
if "ace" in scream:  # (the screamer's face last on the comms screen, yelling, into the drop)
    faces.remove(ace)
    faces.append(ace)
at = round(DROP - onset, 3)
radio.append({"at": at, "file": scream, "fg": True, "gain": SCREAM_GAIN, "raw": True})
subs.append([at + 0.05, 2.6, '"ALL UNITS — OPEN FIIIIRE!"'])
duck.append([at, DROP + 0.02, -5.0])  # (the build dips under the order; the drop hits at full)

# 6. the Fort-class death's music
mus = [dict(m) for m in v11["music"]]
CUT_AT = 121.89
MUSIC_FLOOR = -7.0
if opt("--fortmix") != "v11":
    end0 = mus[0]["len"] + mus[1]["len"]
    fade_at = mus[0]["len"] - mus[0]["fadeout"]  # (v11's fade starts here: 117.24)
    mus[0]["len"] = CUT_AT
    mus[0]["fadeat"] = round(fade_at, 3)
    mus[0]["floor"] = MUSIC_FLOOR
    mus[0]["fadecurve"] = 1.0
    mus[1]["len"] = round(end0 - CUT_AT, 3)

cut = dict(v11)
cut["_doc"] = ("Trailer v12 cut (docs/trailer_plan_v12.md): v11's grid; no swarm before the drop (flying only), the herd after it; "
               "02's laser death from the side (the fireball); 'ALL UNITS, OPEN FIRE!' screamed onto the drop; infantry v2 and the "
               "current k89 re-shot; the dual-sword 360 spin; the Fort-class death with the music %s." % (
                   "faded out (v11's mix: the alternate)" if opt("--fortmix") == "v11" else "faded to %.0f dB, not out" % MUSIC_FLOOR))
cut.pop("v11", None)
cut["v12"] = sorted({v[0] for v in SWAP.values()} | {"ljtrenchguns", "allyhow", "weavelow", "lineshld", "brguard", "ringlow",
                                                     "ringorbit", "bladeace", "bladeside", "bladeorder", "dfront"})
cut["music"] = mus
cut["radio"] = radio
cut["subs"] = subs
cut["duck"] = duck
cut["cuts"] = cuts
out = opt("--out", R + ("cut_v12_fortv11.json" if opt("--fortmix") == "v11" else "cut_v12.json"))
json.dump(cut, open(out, "w", encoding="utf8", newline="\n"), indent=1, ensure_ascii=False)
print(len(cuts), "pieces,", len(SWAP), "swapped; the scream at %.3f (onset %.2f, the drop %.2f); music 0 len %.2f %s -> %s" % (
    at, onset, DROP, mus[0]["len"], "floor %.0f dB" % mus[0]["floor"] if "floor" in mus[0] else "fade out", out))
