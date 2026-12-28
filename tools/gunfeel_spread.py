"""Dispersion numbers for the guns (2026-10-16): the old model and the new, simulated with the game's formulas,
and the new model's rounds as the game logged them (--spreadlog SPREAD lines).
  python tools/gunfeel_spread.py [game.log ...]
Old (to c0d4918d's bloom): dir = aim + a random cube of +-spread (spread x (1 + 1.5 bloom) on the hand 36 mm
only; bloom +0.04 a round, -0.8 a second always). New (Weapons.BLOOM): a uniform disc of half-angle
spread x (1 + bloom^2 (full - 1)), bloom +1/rounds a round, closing 3 a second after 0.12 s quiet.
Reports the mean and 90th-percentile angle off the aim (mrad) and the radius that holds 90 % of the rounds
at 300 m, for a single aimed round, the 18th round of a held burst (1 s at 18 a second) and the 36th.
"""
import re, sys
import numpy as np

GUNS = {  # name: (spread, rate, slot kind, new rounds-to-full, new full factor)
    "hand 36 mm (AC Type 87)": (0.004, 18.0, "hand36", 24.0, 4.0),
    "pylon 36 mm (87-P)": (0.006, 14.0, "pylon36", 20.0, 3.5),
    "57 mm (pylon AP)": (0.0025, 3.0, "ac57", 6.0, 2.5),
    "120 mm HE (Type 87)": (0.004, 1.6, "c120", 3.0, 1.8),
}
rng = np.random.default_rng(1)


def old_dev(spread, n, hand):
    b = 0.0
    out = []
    for k in range(n):
        s = spread * (1 + b * 1.5) if hand else spread
        out.append(s)
        if hand:
            b = min(b + 0.04, 1.0)
        b = max(b - 0.8 / 18.0, 0.0) if hand else b
    return out


def new_dev(spread, n, rounds, full):
    b = 0.0
    out = []
    for k in range(n):
        out.append(spread * (1 + b * b * (full - 1)))
        b = min(b + 1.0 / rounds, 1.0)
    return out


def sample_old(s, m=20000):
    c = rng.uniform(-1, 1, (m, 3)) * s
    return np.hypot(c[:, 0], c[:, 1])  # (the components across the bore)


def sample_new(s, m=20000):
    return s * np.sqrt(rng.uniform(0, 1, m))


def main():
    print("%-26s %-6s %26s %26s %26s" % ("gun", "model", "single round", "round 18 (held)", "round 36 (held)"))
    for name, (sp, rate, kind, rounds, full) in GUNS.items():
        for model in ("old", "new"):
            ss = old_dev(sp, 40, kind == "hand36") if model == "old" else new_dev(sp, 40, rounds, full)
            cells = []
            for k in (0, 17, 35):
                d = sample_old(ss[k]) if model == "old" else sample_new(ss[k])
                cells.append("%5.2f / %5.2f mrad %4.1f m" % (d.mean() * 1000, np.percentile(d, 90) * 1000, np.percentile(d, 90) * 300))
            print("%-26s %-6s %s" % (name, model, " ".join("%26s" % c for c in cells)))
    for path in sys.argv[1:]:
        per = {}
        for line in open(path, encoding="utf-8", errors="replace"):
            m = re.match(r"SPREAD (\w+) (\d) (\w+) bloom ([\d.]+) cone ([\d.]+) mrad off ([\d.]+) mrad", line)
            if m:
                per.setdefault(m.group(3), []).append((float(m.group(4)), float(m.group(6))))
        print(path)
        for kind, v in per.items():
            a = np.array(v)
            lo = a[a[:, 0] < 0.15][:, 1]
            hi = a[a[:, 0] > 0.8][:, 1]
            print("  %-8s rounds %4d  tight (bloom<0.15) n=%3d mean %.2f mrad  | bloomed (>0.8) n=%3d mean %.2f p90 %.2f mrad (%.1f m at 300 m)" % (
                kind, len(a), lo.size, lo.mean() if lo.size else 0, hi.size, hi.mean() if hi.size else 0,
                np.percentile(hi, 90) if hi.size else 0, (np.percentile(hi, 90) if hi.size else 0) * 0.3))


if __name__ == "__main__":
    main()
