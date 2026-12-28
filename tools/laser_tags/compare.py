"""The two logs of tools/laser_tags/mp.sh side by side: where the guest has a Laser-class group asleep, unseen or missing and the host hasn't."""
import re, sys
R = re.compile(r"^LT (?:host|guest) (\d+) blob (\d+) nest (-?\d+) n (\d+) asleep (\w+) hidden (\w+) shown (\w+) drawn (\w+)")
H = re.compile(r"^LT (?:host|guest) (\d+) heavy (\d+) alive (\w+) up (\w+) marked (\S+)")
def read(p):
    a, b = {}, {}
    for l in open(p, encoding="utf8", errors="replace"):
        m = R.match(l)
        if m: a[int(m[1]), int(m[2])] = m.groups()[2:]
        m = H.match(l)
        if m: b[int(m[1]), int(m[2])] = m.groups()[2:]
    return a, b
(h, hh), (g, gh) = read(sys.argv[1]), read(sys.argv[2])
last = max([int(m[1]) for m in re.finditer(r"^LT guest (\d+) ", open(sys.argv[2], encoding="utf8", errors="replace").read(), re.M)] or [0])
bad = {}
for (t, bi), v in sorted(h.items()):
    if t < 12 or t > last: continue
    w = g.get((t, bi))
    if w is None: k = "missing on the guest"
    elif v[2] == "false" and w[2] == "true": k = "awake on the host, ASLEEP on the guest"
    elif v[4] == "true" and w[4] == "false": k = "shown on the host, not on the guest"
    else: continue
    bad.setdefault((bi, k), []).append(t)
n = len({bi for _, bi in h})
print("COMPARE %d groups with Laser-class on the host, %d on the guest, to %d s" % (n, len({bi for _, bi in g}), last))
for (bi, k), ts in sorted(bad.items()):
    print("  blob %d: %s, %d samples, %d-%d s" % (bi, k, len(ts), ts[0], ts[-1]))
for (t, i), v in sorted(hh.items()):
    if (t, i) in gh and gh[t, i] != v: bad.setdefault(("heavy", i, v, gh[t, i]), []).append(t)
for k, ts in bad.items():
    if k[0] == "heavy": print("  heavy %d: host (alive, up, marked) %s, guest %s, %d samples, %d-%d s" % (k[1], k[2], k[3], len(ts), ts[0], ts[-1]))
F = re.compile(r"^LT (?:host|guest) (\d+) formation (\d+) (asleep|awake) drawn (\w+), (\d+) up")
def naps(p):
    d = {}
    for l in open(p, encoding="utf8", errors="replace"):
        m = F.match(l)
        if m: d.setdefault(int(m[2]), []).append((int(m[1]), m[3], m[5]))
    return d
nh, ng = naps(sys.argv[1]), naps(sys.argv[2])
def at(l, t): return ([x for x in l if x[0] <= t] or [(0, "?", "?")])[-1]
for bi, l in sorted(nh.items()):
    ts = [t for t in range(12, last + 1, 2) if at(l, t)[1] == "awake" and at(ng.get(bi, []), t)[1] == "asleep"]
    if len(ts) > 3:
        print("  formation %d: awake on the host, ASLEEP (undrawn) on the guest, %d samples, %d-%d s, %s up" % (bi, len(ts), ts[0], ts[-1], at(l, ts[0])[2]))
        bad.setdefault(("formation", bi), []).extend(ts)
long = [k for k, ts in bad.items() if len(ts) > 3]
print("COMPARE", "FAIL" if long or not (h or hh) else "PASS")
