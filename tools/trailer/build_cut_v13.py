"""Builds tools/trailer/cut_v13.json from cut_v12.json (docs/trailer_plan_v13.md), the Developer's notes on v12:
1. the drop's cry by a FEMALE voice: 全機、撃てぇぇぇーーっ！ (Hayabusa, scream_v13*_ja.json), the held vowel on the drop,
   her face last on the comms screen, yelling; subtitle "ALL UNITS — OPEN FIIIIRE!";
2. 0:47.65, 02's laser death with the new laser kill (scripts/laser_kill.gd): the hole burned through the cockpit,
   then the blast tearing the machine apart (lkblast2: --lk=blast --lk-spot=cockpit);
3. the HARD DASH into a cut after the drop (dashside, two beats, in place of flipsh + gunfp's repeats);
4. 1:52's spin re-shot as a real dual-sword 360 (spin360: your own Q+E, both swords, round twice, from outside);
5. the new title art (assets/ui/title_bg.png, master 8ba8fb71: the title painted in): edit.py's TITLE_ART, nothing here.
Run from the repo root: python tools/trailer/build_cut_v13.py [--fortmix v11] [--scream <wav> --onset <s> --speaker <NAME>]"""
import json
import sys

R = "tools/trailer/"
args = sys.argv[1:]
opt = lambda k, d=None: args[args.index(k) + 1] if k in args else d
fort = opt("--fortmix") == "v11"
base = json.load(open(R + ("cut_v12_fortv11.json" if fort else "cut_v12.json"), encoding="utf8"))
v11 = json.load(open(R + "cut_v11.json", encoding="utf8"))
cuts = [c[:4] + [dict(c[4])] if c[0] == "shot" else list(c) for c in base["cuts"]]


def find(name, t=None):
    for i, c in enumerate(cuts):
        if c[0] == "shot" and c[1] == name and (t is None or abs(c[2] - t) < 0.01):
            return i
    raise SystemExit("no %s @ %s" % (name, t))


def swap(i, cap, t, o=None):
    c = cuts[i]
    c[1], c[2] = cap, float(t)
    if o is not None:
        keep = {k: v for k, v in c[4].items() if k in ("flash", "fadein", "fadeout")}
        keep.update(o)
        c[4] = keep


swap(find("lasedx2"), "lkblast2", 10.0, {})       # 2. the new laser kill: the hole, then the blast
swap(find("spinorbit"), "spin360", 1.75, {})      # 4. your Q+E: two full turns from 1.8 to 3.1 s
i = find("flipsh", 3.0)                           # 3. the hard dash: the skim, the retro plant, the skid into the cut
assert cuts[i + 1][0] == "shot" and cuts[i + 1][1] == "gunfp", cuts[i + 1]
swap(i, "dashside", 9.7, {})
cuts[i][3] = cuts[i + 1][3]
del cuts[i + 1]

# 1. the female cry
DROP = 75.391
scream = opt("--scream", "audio/trailer/radio/scream_v13_hayabusa.wav")
onset = float(opt("--onset", "1.42"))  # (the held "uteee" from 1.42 s into the file: scream_trim.py)
speaker = opt("--speaker", "HAYABUSA")
gain = float(opt("--scream-gain", "7"))
radio = [dict(r) for r in base["radio"] if "scream" not in r["file"]]
at = round(DROP - onset, 3)
radio.append({"at": at, "file": scream, "fg": True, "gain": gain, "raw": True})
subs = [list(s) for s in base["subs"] if "OPEN FIIIIRE" not in s[2]]
subs.append([at + 0.05, 2.6, '"ALL UNITS — OPEN FIIIIRE!"'])
duck = [d for d in base.get("duck", []) if abs(float(d[1]) - (DROP + 0.02)) > 0.01]
duck.append([at, DROP + 0.02, -5.0])
por = next(c for c in cuts if c[0] == "portraits")
faces = [list(f) for f in next(c for c in v11["cuts"] if c[0] == "portraits")[2]["faces"]]  # (v11's order)
who = next(f for f in faces if f[2] == speaker)
faces.remove(who)
who[3] = "yell"
faces.append(who)  # (the screamer last, yelling, into the drop)
por[2] = dict(por[2], faces=faces)

ts = next(c for c in cuts if c[0] == "titleseq")  # 5. the new title art shown whole (its cast at the bottom edge)
ts[2] = dict(ts[2], art_scale=1.0)

cut = dict(base)
cut["_doc"] = ("Trailer v13 cut (docs/trailer_plan_v13.md): v12's, with the drop's cry by %s (female, Japanese), 02's laser death "
               "with the new laser kill (the blast), the hard dash into a cut, a real dual-sword 360 (your Q+E, from outside), the new "
               "title art; the Fort-class death's music %s." % (speaker, "faded out (v11's: the alternate)" if fort else "faded to -7 dB"))
cut.pop("v12", None)
cut["v13"] = ["lkblast2", "spin360", "dashside"]
cut["radio"], cut["subs"], cut["duck"], cut["cuts"] = radio, subs, duck, cuts
out = opt("--out", R + ("cut_v13_fortv11.json" if fort else "cut_v13.json"))
json.dump(cut, open(out, "w", encoding="utf8", newline="\n"), indent=1, ensure_ascii=False)
print(len(cuts), "pieces; the cry (%s) at %.3f, onset %.2f -> %s" % (speaker, at, onset, out))
