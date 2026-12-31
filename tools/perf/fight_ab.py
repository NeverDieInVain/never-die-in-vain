"""Does an update saving change how the AI wing fights? Mortal pilots, old and new side by side (tools/perf/fight_ab_scenes.json).

  python tools/perf/fight_ab.py [runs a side and scene = 8] [out folder] [--old="--far-pose=0 --ai-third=0"] [--new=""] [--scenes=a,b] [--jobs=5]

Headless and muted. Old and new alternate, so both see the same busy PC. Per class: lost, kills, rounds fired a second up, damage taken,
knock-downs; the p of the losses (Fisher) and of the per-run totals (a permutation test). Seeds don't replay a fight: compare the sums.
"""
import json, math, os, random, re, subprocess, sys, time
from concurrent.futures import ThreadPoolExecutor
R = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
opt = dict(a[2:].split("=", 1) for a in sys.argv[1:] if a.startswith("--"))
pos = [a for a in sys.argv[1:] if not a.startswith("--")]
N = int(pos[0]) if pos else 8
OUT = os.path.abspath(pos[1]) if len(pos) > 1 else os.path.join(R, "recordings", "fight_ab_" + time.strftime("%Y%m%d_%H%M%S"))
OLD = opt.get("old", "--far-pose=0 --ai-third=0").split()
NEW = opt.get("new", "").split()
SCENES = opt.get("scenes", "fight_ab,fight_ab_laser").split(",")
G = subprocess.run(["bash", "-c", "source tools/godot_path.sh; cygpath -m \"$G\" 2>/dev/null || echo \"$G\""], cwd=R, capture_output=True, text=True).stdout.strip()
os.makedirs(OUT, exist_ok=True)
LINE = re.compile(r"^WINGTALLY (\S+) (\S+) kills (\d+) big (\d+) blade (\d+) shots (\d+) dmg (\d+) hull (-?\d+)% downs (\d+) up ([\d.]+) dead (-?[\d.]+) every3 (\d+)% (.*)")


def one(job):
    sc, side, i = job
    log = os.path.join(OUT, f"{sc}_{side}_{i}.log")
    cmd = [G, "--headless", "--audio-driver", "Dummy", "--path", ".", "--fixed-fps", "60", "--", "--debug-scenes-file=tools/perf/fight_ab_scenes.json",
           "--debug-scene=" + sc, "--test-callsign=REAPER", "--anim-view=2560x1440", "--build-cache=fight_ab", "--wing-tally=45", "--quit=75"]
    with open(log, "w", encoding="utf8") as f:
        try:
            subprocess.run(cmd + (NEW if side == "new" else OLD), cwd=R, stdout=f, stderr=subprocess.STDOUT, timeout=280)
        except subprocess.TimeoutExpired:
            pass
    t = open(log, encoding="utf8", errors="replace").read()
    rows = [m.groups() for m in map(LINE.match, t.splitlines()) if m]
    return sc, side, rows, t.count("SCRIPT ERROR")


def fisher(a, n, b, m):
    k, tot = a + b, n + m
    p = lambda x: math.comb(n, x) * math.comb(m, k - x) / math.comb(tot, k)
    p0 = p(a)
    return min(1.0, sum(p(x) for x in range(max(0, k - m), min(k, n) + 1) if p(x) <= p0 * 1.0000001))


def perm(a, b):
    if len(a) < 2 or len(b) < 2:
        return 1.0
    mean = lambda v: sum(v) / len(v)
    d, al, hit, rng = abs(mean(a) - mean(b)), a + b, 0, random.Random(1)
    for _ in range(4000):
        rng.shuffle(al)
        hit += abs(mean(al[:len(a)]) - mean(al[len(a):])) >= d - 1e-9
    return hit / 4000


jobs = [(s, k, i) for i in range(N) for s in SCENES for k in ("old", "new")]
with ThreadPoolExecutor(int(opt.get("jobs", 5))) as ex:
    res = list(ex.map(one, jobs))
print("old =", " ".join(OLD), "| new =", " ".join(NEW) or "as shipped", "| logs", OUT)
for sc in SCENES + (["all"] if len(SCENES) > 1 else []):
    got = {k: [r[2] for r in res if r[1] == k and r[2] and sc in (r[0], "all")] for k in ("old", "new")}
    print(f"\n{sc}: runs {len(got['old'])} old, {len(got['new'])} new")
    for c in ("ROOKIE", "PILOT", "VETERAN", "ACE", "all"):
        s = {}
        for k in got:
            runs = [[r for r in run if c in (r[1], "all")] for run in got[k]]
            fl = [r for run in runs for r in run]
            up = sum(float(r[9]) for r in fl) or 1.0
            s[k] = dict(n=len(fl), lost=sum(float(r[10]) >= 0 for r in fl), kills=sum(int(r[2]) for r in fl), sps=sum(int(r[5]) for r in fl) / up,
                        dmg=sum(int(r[6]) for r in fl), downs=sum(int(r[8]) for r in fl), e3=sum(int(r[11]) for r in fl) / max(len(fl), 1),
                        rk=[sum(int(r[2]) for r in run) for run in runs], rs=[sum(int(r[5]) for r in run) / max(sum(float(r[9]) for r in run), 1) for run in runs])
        o, w = s["old"], s["new"]
        if not o["n"] or not w["n"]:
            continue
        print(f"  {c:8} lost {o['lost']}/{o['n']} -> {w['lost']}/{w['n']} (p {fisher(o['lost'], o['n'], w['lost'], w['n']):.2f})  kills {o['kills']/o['n']:.1f} -> {w['kills']/w['n']:.1f} (p {perm(o['rk'], w['rk']):.2f})"
              f"  rounds/s {o['sps']:.1f} -> {w['sps']:.1f} (p {perm(o['rs'], w['rs']):.2f})  dmg {o['dmg']/o['n']:.0f} -> {w['dmg']/w['n']:.0f}  downs {o['downs']} -> {w['downs']}  every 3rd tick {o['e3']:.0f}% -> {w['e3']:.0f}%")
print("\nscript errors:", sum(r[3] for r in res), "| runs with no tally:", sum(not r[2] for r in res))
