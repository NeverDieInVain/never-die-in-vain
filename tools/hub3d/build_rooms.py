"""Rebuild every 3D room (build_all.py once per HUB3D_ROOM) and print a table of each one's software render vs its
painting: the committed numbers (git HEAD's soft_stats.json) beside the fresh ones.
usage: python tools/hub3d/build_rooms.py [room ...]      (default: every tools/hub3d/rooms/<room>.json)
"""
import glob, json, os, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
rooms = sys.argv[1:] or sorted(os.path.basename(p)[:-5] for p in glob.glob(os.path.join(HERE, "rooms", "*.json")))


def src(room):
    return "assets/lounge/hub3d/src" if room == "hub" else "assets/lounge/rooms3d/%s/src" % room


def committed(room):
    try:
        return json.loads(subprocess.run(["git", "show", "HEAD:%s/soft_stats.json" % src(room)], cwd=ROOT,
                                         capture_output=True, check=True, text=True).stdout)
    except Exception:
        return None


rows = []
for r in rooms:
    before = committed(r)
    env = dict(os.environ, HUB3D_ROOM=r)
    p = subprocess.run([sys.executable, os.path.join(HERE, "build_all.py")], cwd=ROOT, env=env,
                       capture_output=True, text=True)
    ok = p.returncode == 0
    if not ok:
        print("== %s FAILED ==\n%s" % (r, (p.stdout + p.stderr)[-3000:]))
    after = json.load(open(os.path.join(ROOT, src(r), "soft_stats.json"))) if ok else None
    rows.append((r, before, after))
    print("%-10s %s" % (r, "ok" if ok else "FAILED"), flush=True)

f = lambda s, k: ("%.3f" % s[k]) if s and k in s else "-"
print("\n%-10s | %-9s %-9s | %-9s %-9s %-8s" % ("room", "was exact", "was w4", "now exact", "now w4", "mean"))
for r, b, a in rows:
    print("%-10s | %-9s %-9s | %-9s %-9s %-8s" % (r, f(b, "exact_pct"), f(b, "within4_pct"), f(a, "exact_pct"),
                                                   f(a, "within4_pct"), f(a, "mean_abs")))
