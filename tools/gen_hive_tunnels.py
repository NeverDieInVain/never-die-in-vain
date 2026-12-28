"""THE HIVE'S TUNNELS: the seeded network generator (docs/maps/hive_tunnels.md).

Places the Blender kit's pieces (assets/hive/hive_tunnel_kit.json, the manifest tools/blender/hive_tunnel_kit.py
writes; only PLACEMENT is generated here, never geometry) into a chaotic, branching network under the Hive's surface
map, from gate g05 inward and down to the rim of the main shaft under the monument. Writes:

  data/zones/hive_tunnels_layout.json   every piece's transform (world metres, x east, y up, z south), its
                                        refinement (0 bare rock .. 1 most alien), the collision volumes, solids and
                                        lights: what scripts/hive_tunnels.gd builds and collides with
  data/zones/hive_tunnels_points.json   named points for the debug scenes (the gate mouth, a junction, the halls,
                                        the shaft rim ...)

  python tools/gen_hive_tunnels.py [--seed=N] [--diagram=DIR]

The network (the Developer, 2026-10-24: it should look chaotic to a human, not planned; exploring is half the
mission): junction chambers turned to odd angles, tunnels that climb and dip and pass over and under each other, loops,
dead ends sealed by sleeper skins, shafts linking levels, halls several tunnels feed into, the whole trending inward and
downward so there IS a way to the main shaft's rim, but not an obvious one. Nothing marks the right way.
Every junction can be joined to any other: a tunnel is wedges (7.5-degree level bends) out of the first port, ONE
straight drift (its grade and a slight skew absorbed by shearing the module), wedges into the second port.
Deterministic from the seed and the manifest.
"""
import json
import math
import os
import random
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
KIT = json.load(open(os.path.join(ROOT, "assets", "hive", "hive_tunnel_kit.json"), encoding="utf8"))
P = KIT["pieces"]
HIVE = json.load(open(os.path.join(ROOT, "data", "zones", "hive.json"), encoding="utf8"))
HPTS = json.load(open(os.path.join(ROOT, "data", "zones", "hive_points.json"), encoding="utf8"))["waypoints"]

R = 27.0  # m: the bore's radius (0.3 x g05's 90 m mouth: the surface gate's throat)
CY = KIT["bore"]["cy"]
LAT = KIT["lattice_deg"]
GATE = "g05"
SHAFT_C = (float(HIVE["hive"]["c"][0]), float(HIVE["hive"]["c"][1]))
TOP_Y = 200.0  # m: no chamber's top above this (85 m under the plain)
RIM_FLOOR = -230.0  # m: the gallery's floor at the main shaft's rim (515 m under the plain)
CLEAR = 2.0 * R + 10.0  # m: the least distance between two tunnels' axes that aren't joined (rock between)
SKEW_MAX = 4.6  # degrees a straight may be sheared off its lattice heading
GRADE_MAX = 30.0  # degrees (steep climbs and drops: the Developer's verticality)
# the bores' sizes (the Developer, round 2: squeeze and open space in turn): the cramped one (34 m, walk-only: a standing
# TSF is 16-18 m tall, 8 m across; its crown 27 m over the floor, no room to hover over anything), the usual (54 m), the
# trunk (82 m); a tunnel tapers to its size after its first bends and back before its last (the taper pieces)
SIZE_P = {"n": 0.33, "m": 0.4, "w": 0.27}  # the shares of the tunnels by size
SIZE_K = {"n": P["taper_n"]["k"], "m": 1.0, "w": P["taper_w"]["k"]}  # their radius, x R
LPm = P["drift"]["len"]  # a module's length, x its radius


# --- small vector maths (3-tuples) ----------------------------------------------------------------------------------

def add(a, b):
    return (a[0] + b[0], a[1] + b[1], a[2] + b[2])


def sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def mul(a, k):
    return (a[0] * k, a[1] * k, a[2] * k)


def dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def length(a):
    return math.sqrt(dot(a, a))


def heading(yaw):
    r = math.radians(yaw)
    return (-math.sin(r), 0.0, -math.cos(r))


def right_of(yaw):
    r = math.radians(yaw)
    return (math.cos(r), 0.0, -math.sin(r))


def bearing(d):
    """The yaw (degrees) whose heading is the horizontal direction d."""
    return math.degrees(math.atan2(-d[0], -d[2]))


def wrap(a):
    return (a + 180.0) % 360.0 - 180.0


def seg_dist(p1, q1, p2, q2):
    """The least distance between segments p1q1 and p2q2."""
    d1, d2, r = sub(q1, p1), sub(q2, p2), sub(p1, p2)
    a, e, f = dot(d1, d1), dot(d2, d2), dot(d2, r)
    if a < 1e-9 and e < 1e-9:
        return length(r)
    if a < 1e-9:
        s, t = 0.0, min(1.0, max(0.0, f / e))
    else:
        c = dot(d1, r)
        if e < 1e-9:
            t, s = 0.0, min(1.0, max(0.0, -c / a))
        else:
            b = dot(d1, d2)
            den = a * e - b * b
            s = min(1.0, max(0.0, (b * f - c * e) / den)) if den > 1e-9 else 0.0
            t = (b * s + f) / e
            if t < 0.0:
                t, s = 0.0, min(1.0, max(0.0, -c / a))
            elif t > 1.0:
                t, s = 1.0, min(1.0, max(0.0, (b - c) / a))
    return length(sub(add(p1, mul(d1, s)), add(p2, mul(d2, t))))


# --- placing pieces --------------------------------------------------------------------------------------------------

class Piece:
    """A placed kit piece: basis columns X, Y, Z (world, scaled) and origin O; xf(p) maps unit space to world."""

    def __init__(self, kind, X, Y, Z, O, tier="inner", refine=1.0, mesh=None, yaw=0.0, mirror=False, S=R):
        self.kind, self.X, self.Y, self.Z, self.O = kind, X, Y, Z, O
        self.tier, self.refine, self.yaw, self.mirror = tier, refine, yaw, mirror
        self.mesh = mesh or kind
        self.S = S  # m: the piece's unit (the bore's radius at its entry)

    def xf(self, p):
        return add(self.O, add(mul(self.X, p[0]), add(mul(self.Y, p[1]), mul(self.Z, p[2]))))


def node_piece(kind, pos, yaw, mirror=False):
    X = mul(right_of(yaw), R * (-1.0 if mirror else 1.0))
    Z = mul(heading(yaw), -R)
    return Piece(kind, X, (0.0, R, 0.0), Z, pos, yaw=yaw, mirror=mirror)


def ports_of(pc):
    out = []
    for pt in P[pc.kind]["ports"]:
        y = pt["yaw"]
        out.append({"p": pc.xf(pt["p"]), "yaw": wrap(pc.yaw + (-y if pc.mirror else y))})
    return out


class Net:
    def __init__(self, seed):
        self.rng = random.Random(seed)
        self.seed = seed
        self.pieces = []
        self.nodes = []  # {"pc", "ports": [{"p", "yaw", "used"}], "kind", "id", "f"}
        self.tunnels = []  # {"a": (node, port), "b": ..., "segs": [(p, q)], "len"}
        self.blobs = []  # (node index, p, q, r): every node's bulk, for clearance
        self.caps = []  # walls across a bore's end: the skins, the main shaft's lip ({p: the bore's centre, n: back into the open, r})
        self.skins = []  # {node, port, p: the skin's floor centre, yaw: out of the chamber, tunnel: its dead end's index or None}
        g = HPTS["gate_" + GATE]
        self.G = (float(g["x"]), float(g["z"]))
        self.mouth_y = float(g["mouth_y"])
        self.gate_r = float(g["r"])
        d = (SHAFT_C[0] - self.G[0], 0.0, SHAFT_C[1] - self.G[1])
        self.F = length(d)
        self.yaw0 = bearing(d)  # the bearing in: the lattice's offset
        self.u = heading(self.yaw0)
        self.v = right_of(self.yaw0)

    def lat(self, yaw):
        """yaw rounded onto the lattice (offset to the bearing in)."""
        return wrap(self.yaw0 + round(wrap(yaw - self.yaw0) / LAT) * LAT)

    def world(self, f, s, y):
        return (self.G[0] + self.u[0] * f + self.v[0] * s, y, self.G[1] + self.u[2] * f + self.v[2] * s)

    def progress(self, p):
        return dot(sub(p, (self.G[0], 0.0, self.G[1])), self.u) / self.F

    def refine_at(self, p):
        """0 bare rock at the gate .. 1 at the main shaft: by how far in and how deep."""
        f = min(1.0, max(0.0, self.progress(p)))
        dpt = min(1.0, max(0.0, (self.exit_y - p[1]) / (self.exit_y - RIM_FLOOR)))
        return min(1.0, max(0.0, 0.62 * f + 0.38 * dpt))

    @staticmethod
    def tier_of(k):
        return "outer" if k < 0.3 else ("mid" if k < 0.62 else "inner")

    def add_node(self, kind, pc, nid):
        pc.refine = self.refine_at(pc.O)
        if "outer" in P[kind]["tiers"] and len(P[kind]["tiers"]) > 1:
            pc.tier = self.tier_of(pc.refine)
        else:
            pc.tier = P[kind]["tiers"][0]
        pc.mesh = kind
        n = {"pc": pc, "ports": [dict(p, used=False) for p in ports_of(pc)], "kind": kind, "id": nid, "links": 0}
        self.nodes.append(n)
        self.pieces.append(pc)
        idx = len(self.nodes) - 1
        for v in P[kind]["vols"]:
            if v["t"] == "seg":
                self.blobs.append((idx, pc.xf(v["a"]), pc.xf(v["b"]), R))
            elif v["t"] == "room":
                c = pc.xf(v["c"])
                self.blobs.append((idx, c, add(c, (0, v["h"] * R, 0)), v["r"] * R))
            elif v["t"] == "vault":
                c = pc.xf(v["c"])
                a = pc.xf((0, 1.0, v["c"][2] + v["l"] - v["w"]))
                b = pc.xf((0, 1.0, v["c"][2] - v["l"] + v["w"]))
                self.blobs.append((idx, a, b, v["w"] * R))
            elif v["t"] == "well":
                c = pc.xf(v["c"])
                self.blobs.append((idx, add(c, (0, v["y0"] * R, 0)), add(c, (0, v["y1"] * R, 0)), v["r"] * R))
        return n

    # --- a tunnel between two ports ---

    def wedge_step(self, p, yaw, left):
        lx = P["wedge"]["ports"][1]["p"]
        side = -1.0 if left else 1.0
        q = add(p, add(mul(right_of(yaw), lx[0] * R * side), mul(heading(yaw), -lx[2] * R)))
        return q, wrap(yaw + (LAT if left else -LAT))

    def arc(self, p, yaw, to_yaw):
        """Wedges from p heading yaw round to to_yaw: [(p, yaw, left)] for each wedge, the end point."""
        d = wrap(to_yaw - yaw)
        n = int(round(abs(d) / LAT))
        out = []
        for _ in range(n):
            out.append((p, yaw, d > 0))
            p, yaw = self.wedge_step(p, yaw, d > 0)
        return out, p

    def route(self, pa, ya, pb, yb):
        """A tunnel from port (pa, outward ya) to port (pb, outward yb): (wedges at a, straight (p1, p2, h), wedges
        at b) or None."""
        h = self.lat(bearing(sub(pb, pa)))
        for _ in range(5):
            wa, p1 = self.arc(pa, ya, h)
            wb_out, p2 = self.arc(pb, yb, wrap(h + 180.0))  # walked outward from b
            d = sub(p2, p1)
            hb = bearing(d)
            nh = self.lat(hb)
            if nh == h:
                break
            h = nh
        lh = math.hypot(d[0], d[2])
        if lh < 0.9 * R:
            return None
        if abs(wrap(hb - h)) > SKEW_MAX:
            return None
        if math.degrees(math.atan2(abs(d[1]), lh)) > GRADE_MAX:
            return None
        if abs(wrap(h - ya)) > 150 or abs(wrap(h + 180 - yb)) > 150:
            return None
        # the wedges into b, placed in the tunnel's own direction (from p2 heading h round to yb + 180)
        wb, end = self.arc(p2, h, wrap(yb + 180.0))
        if length(sub(end, pb)) > 0.5:
            return None
        return wa, (p1, p2, h), wb

    def tunnel_segs(self, rt, size="m"):
        """The tunnel's axis for the clearance check: (p, q, r) a piece."""
        wa, (p1, p2, h), wb = rt
        segs = []
        for p, yaw, left in wa + wb:
            q, _ = self.wedge_step(p, yaw, left)
            segs.append((add(p, (0, CY * R, 0)), add(q, (0, CY * R, 0)), R))
        rt_ = R * SIZE_K[size]
        segs.append((add(p1, (0, CY * max(R, rt_), 0)), add(p2, (0, CY * max(R, rt_), 0)), max(R, rt_)))
        return segs

    def clear(self, segs, skip_nodes):
        for s in segs:
            for t in self.tunnels:
                for o in t["segs"]:
                    if seg_dist(s[0], s[1], o[0], o[1]) < s[2] + o[2] + 10.0:
                        return False
            for idx, a, b, r in self.blobs:
                if idx in skip_nodes:
                    continue
                if seg_dist(s[0], s[1], a, b) < r + s[2] + 10.0:
                    return False
        return True

    def size_ok(self, rt, size):
        """Room on the straight for a taper each end and a module of its own size between."""
        if size == "m":
            return True
        wa, (p1, p2, h), wb = rt
        lh = math.hypot(p2[0] - p1[0], p2[2] - p1[2])
        return lh > LPm * R * 2.0 + LPm * R * SIZE_K[size] * 1.5

    def bore(self, kind, a, b, h, S, mirror, back=False):
        """A bore module from a to b (floor centres), its sections square to the lattice heading h, sheared to the
        grade and the skew, at size S (m); back: placed from b toward a (a taper's way back to the usual size)."""
        if back:
            a, b, h = b, a, wrap(h + 180.0)
        X = mul(right_of(h), S * (-1.0 if mirror else 1.0))
        Z = mul(sub(b, a), -1.0 / LPm)
        pc = Piece(kind, X, (0.0, S, 0.0), Z, a, yaw=h, mirror=mirror, S=S)
        pc.refine = self.refine_at(add(a, mul(sub(b, a), 0.5)))
        pc.tier = self.tier_of(pc.refine)
        if kind == "drift":  # (one of the four wandering variants, by where it lies: no draw from the network's dice)
            pc.mesh = "drift_v%d" % int(abs(math.sin(a[0] * 0.0137 + a[2] * 0.0291) * 9973.0) % 4)
        self.pieces.append(pc)

    def build_tunnel(self, rt, ends, size="m"):
        wa, (p1, p2, h), wb = rt
        for p, yaw, left in wa + wb:
            pc = node_piece("wedge", p, yaw, mirror=left)
            pc.refine = self.refine_at(p)
            pc.tier = self.tier_of(pc.refine)
            pc.mesh = "wedge"
            self.pieces.append(pc)
        d = sub(p2, p1)
        lh = math.hypot(d[0], d[2])
        mirror = self.rng.random() < 0.5
        St = R * SIZE_K[size]
        q1, q2 = p1, p2
        if size != "m":  # the tapers: down to the cramped bore or up to the trunk, and back at the far end
            ft = LPm * R / lh
            q1 = add(p1, mul(d, ft))
            q2 = add(p2, mul(d, -ft))
            tk = "taper_n" if size == "n" else "taper_w"
            self.bore(tk, p1, q1, h, R, mirror)
            self.bore(tk, q2, p2, h, R, not mirror, back=True)
        dm = sub(q2, q1)
        n = max(1, int(round(math.hypot(dm[0], dm[2]) / (LPm * St))))
        for k in range(n):
            self.bore("drift", add(q1, mul(dm, k / n)), add(q1, mul(dm, (k + 1) / n)), h, St, mirror)
        segs = self.tunnel_segs(rt, size)
        self.tunnels.append({"ends": ends, "segs": segs, "len": lh + (len(wa) + len(wb)) * P["wedge"]["len"] * R,
                             "grade": math.degrees(math.atan2(d[1], lh)), "size": size, "line": self.tunnel_line(rt, size)})

    def tunnel_line(self, rt, size):
        """The tunnel's floor centre line for the BETA's routing (docs/maps/hive_tunnel_swarm.md): [(point, bore
        radius)] from its first port through every bend, the tapers and the straight, to its second port (or its
        dead end's skin)."""
        wa, (p1, p2, h), wb = rt
        out = []

        def push(p, r):
            if out and length(sub(p, out[-1][0])) < 0.05:
                return
            out.append((p, r))
        for p, yaw, left in wa:
            push(p, R)
        push(p1, R)
        if size != "m":
            d = sub(p2, p1)
            ft = LPm * R / math.hypot(d[0], d[2])
            push(add(p1, mul(d, ft)), R * SIZE_K[size])
            push(add(p2, mul(d, -ft)), R * SIZE_K[size])
        push(p2, R)
        for p, yaw, left in wb:
            q, _ = self.wedge_step(p, yaw, left)
            push(q, R)
        return out

    def free_ports(self, n):
        return [k for k, p in enumerate(n["ports"]) if not p["used"]]

    def connect(self, ia, ib, tries=3):
        """Try to join node ia to node ib by their best-facing free ports."""
        A, B = self.nodes[ia], self.nodes[ib]
        ca, cb = A["pc"].O, B["pc"].O
        cand = []
        for ka in self.free_ports(A):
            pa = A["ports"][ka]
            for kb in self.free_ports(B):
                pb = B["ports"][kb]
                da = abs(wrap(pa["yaw"] - bearing(sub(pb["p"], pa["p"]))))
                db = abs(wrap(pb["yaw"] - bearing(sub(pa["p"], pb["p"]))))
                if da < 110 and db < 110:
                    cand.append((da + db + self.rng.uniform(0, 25), ka, kb))
        cand.sort()
        u = self.rng.random()
        size = "n" if u < SIZE_P["n"] else ("w" if u > 1.0 - SIZE_P["w"] else "m")
        for _, ka, kb in cand[:tries]:
            pa, pb = A["ports"][ka], B["ports"][kb]
            rt = self.route(pa["p"], pa["yaw"], pb["p"], pb["yaw"])
            if rt is None:
                continue
            sz = size if self.size_ok(rt, size) else "m"
            segs = self.tunnel_segs(rt, sz)
            if not self.clear(segs, {ia, ib}):
                if sz == "m":
                    continue
                sz = "m"
                segs = self.tunnel_segs(rt, sz)
                if not self.clear(segs, {ia, ib}):
                    continue
            self.build_tunnel(rt, ((ia, ka), (ib, kb)), sz)
            pa["used"] = pb["used"] = True
            A["links"] += 1
            B["links"] += 1
            return True
        return False

    def seal(self, n, k, dead_end):
        """An unused port: a sleeper skin across it, or first a short dead-end drift (climbing or dipping)."""
        pt = n["ports"][k]
        p, yaw = pt["p"], pt["yaw"]
        if dead_end:
            L = self.rng.uniform(2.5, 7.0) * R
            grade = math.radians(self.rng.uniform(-16, 14))
            q = add(p, add(mul(heading(yaw), L), (0, math.tan(grade) * L, 0)))
            rt = ([], (p, q, yaw), [])
            segs = self.tunnel_segs(rt)
            idx = self.nodes.index(n)
            if self.clear(segs, {idx}):
                self.build_tunnel(rt, ((idx, k), None))
                p = q
        pc = node_piece("skin", p, wrap(yaw + 180.0))
        pc.refine = self.refine_at(p)
        pc.tier = "inner"
        self.pieces.append(pc)
        # (the BETA's way in: a sleeper skin bursts, at the end of its dead-end drift or across the port itself)
        self.skins.append({"node": self.nodes.index(n), "port": k, "p": p, "yaw": yaw,
                           "tunnel": len(self.tunnels) - 1 if (dead_end and p != pt["p"]) else None})
        self.caps.append({"p": r5(add(p, (0, CY * R, 0))), "n": r5(mul(heading(yaw), -1.0)), "r": R})
        pt["used"] = True


def place(net, rng, kind, ff, s_, y, nid, hub_kinds):
    """A chamber of the given kind at progress ff, side s_, its main level at y."""
    yaw = net.lat(net.yaw0 + rng.uniform(-180, 180))
    if kind == "hub":
        kind = hub_kinds[rng.randrange(len(hub_kinds))]
    pos = net.world(ff, s_, y)
    if kind in ("hall", "cavern_s", "cavern_l"):
        yaw = net.lat(net.yaw0 + rng.uniform(-60, 60))
        pos = sub(pos, mul(heading(yaw), P[kind]["size"][1] * 0.5 * R))  # (its origin is its entry port)
    elif kind.startswith("well"):
        pos = sub(pos, (0, P[kind]["h"] * 0.5 * R, 0))  # (its two ports either side of the level)
    elif kind == "chimney":
        pos = sub(pos, (0, 5.0 * R, 0))  # (four levels round this one)
    # (nothing within ~90 m of the plain: the top of whatever this is kept under TOP_Y)
    top = {"hub_pit": (P["hub_pit"]["levels"][-1] + 1.6) * R, "chimney": (P["chimney"]["h"] + 1.6) * R}.get(
        kind, (P[kind]["h"] + 1.6) * R if kind.startswith("well") else (P[kind]["size"][2] * R if "size" in P[kind] else 3.0 * R))
    if pos[1] + top > TOP_Y:
        pos = (pos[0], TOP_Y - top, pos[2])
    pc = node_piece(kind, pos, yaw, mirror=(kind.startswith("hub") and kind != "hub_pit" and rng.random() < 0.5))
    return net.add_node(kind, pc, nid)


def generate(seed):
    net = Net(seed)
    rng = net.rng
    # the gate: its throat under g05's mouth, the elbow heading in along the bearing to the shaft
    throat = P["gate"]["throat"]
    throat_y = net.mouth_y - (HIVE["hive"]["gate_depth"] + 0.06) * net.gate_r
    yaw0 = net.yaw0
    gate_pos = (net.G[0], throat_y, net.G[1])
    gp = node_piece("gate", (0, 0, 0), yaw0)
    o = sub(gate_pos, gp.xf(throat))
    gp = node_piece("gate", o, yaw0)
    net.exit_y = gp.O[1]
    gate = net.add_node("gate", gp, "gate")
    # the chambers in rows on the way in. Each row's kinds drawn from a pool so the pace alternates: tight junctions,
    # caverns and halls; the vertical pieces (shafts between levels, PIT chambers, the CHIMNEY) take the levels apart,
    # and some chambers stand STACKED over others (tunnels over and under each other)
    rows = [0.08, 0.19, 0.30, 0.41, 0.52, 0.63, 0.73, 0.83, 0.92]
    plan = {0: ["hub", "cavern_s"], 1: ["hub", "well4", "hub_pit"], 2: ["cavern_l", "hub", "hub"], 3: ["chimney", "hub", "cavern_s"],
            4: ["hall", "hub", "well5"], 5: ["hub_pit", "cavern_s", "hub"], 6: ["hub", "cavern_l", "well3"],
            7: ["hall", "hub", "hub_pit"], 8: ["hub", "cavern_s"]}
    stacked = {1: 0, 3: 2, 5: 1, 6: 0, 7: 2}  # row -> the index of the chamber another is stacked over or under
    rows_nodes = []
    hub_kinds = ["hub_a", "hub_b", "hub_c", "hub_a", "hub_b"]
    for ri, f in enumerate(rows):
        kinds = list(plan[ri])
        rng.shuffle(kinds)
        lat = sorted(rng.uniform(-1.0, 1.0) for _ in range(len(kinds)))
        span = 950.0 * (0.55 + 0.45 * math.sin(math.pi * f)) * (1.0 - 0.35 * f)
        row = []
        base_y = net.exit_y + (RIM_FLOOR - net.exit_y) * f
        for k, kind in enumerate(kinds):
            s_ = lat[k] * span + rng.uniform(-80, 80)
            ff = f * net.F + rng.uniform(-150, 150)
            # a wander of +-90 m: levels that don't line up, tunnels climbing as well as dipping
            y = base_y + rng.uniform(-95, 85)
            row.append(place(net, rng, kind, ff, s_, y, "%s_r%d_%d" % (kind, ri, k), hub_kinds))
        if ri in stacked:  # a chamber over or under one of the row's: 170-230 m between their floors
            i0 = stacked[ri] % len(row)
            n0 = row[i0]
            c0 = n0["pc"].O
            up = rng.random() < 0.5
            dy = rng.uniform(170, 230) * (1 if up else -1)
            kind = rng.choice(["hub", "hub", "cavern_s"])
            f0 = net.progress(c0) * net.F
            s0 = dot(sub(c0, (net.G[0], 0.0, net.G[1])), net.v)
            row.append(place(net, rng, kind, f0 + rng.uniform(-40, 40), s0 + rng.uniform(-60, 60), c0[1] + dy,
                             "%s_r%d_stack" % (kind, ri), hub_kinds))
        rows_nodes.append([net.nodes.index(n) for n in row])
    # the rim: the main shaft under the monument, its gallery turned to face the last row
    last = rows_nodes[-1]
    lc = sum((net.nodes[i]["pc"].O[0] for i in last)) / len(last), sum((net.nodes[i]["pc"].O[2] for i in last)) / len(last)
    out_b = bearing((lc[0] - SHAFT_C[0], 0.0, lc[1] - SHAFT_C[1]))
    syaw = net.lat(out_b - 180.0)
    sp = node_piece("main_shaft", (SHAFT_C[0], RIM_FLOOR, SHAFT_C[1]), syaw)
    shaft = net.add_node("main_shaft", sp, "main_shaft")
    lip = P["main_shaft"]["vols"][0]["b"]  # (the gallery's end at the lip: the way on is out of reach for now)
    # (the lip: a wall for machines only; rounds fly on out over the rim into the shaft)
    net.caps.append({"p": r5(sp.xf(lip)), "n": r5(heading(wrap(syaw + 180.0))), "r": R, "machines": True})
    ishaft = net.nodes.index(shaft)
    # the spine first (one way in that must exist), then the rest: links forward, sideways, back
    # (each row reached from the last one's chamber if it can be, else from any chamber already reached: the way in
    # may double back and climb before it goes on down)
    spine = [0]
    reached = [0]
    prev = 0
    for ri, row in enumerate(rows_nodes):
        order = sorted(row, key=lambda i: rng.random())
        ok = False
        for src in [prev] + [j for j in reversed(reached) if j != prev]:
            for i in order:
                if net.connect(src, i, tries=8):
                    spine.append(i)
                    reached.append(i)
                    prev = i
                    ok = True
                    break
            if ok:
                break
        if not ok:
            raise RuntimeError("row %d unreachable (seed %d)" % (ri, seed))
    for i in [prev] + [j for j in reversed(reached) if j != prev] + rows_nodes[-1] + rows_nodes[-2]:
        if net.connect(i, ishaft, tries=8):
            spine.append(ishaft)
            break
    else:
        raise RuntimeError("the rim is unreachable (seed %d)" % seed)
    links = 0
    for ri, row in enumerate(rows_nodes):
        prev_row = rows_nodes[ri - 1] if ri > 0 else [0]
        nxt = rows_nodes[ri + 1] if ri + 1 < len(rows_nodes) else []
        for i in row:
            if net.nodes[i]["links"] == 0:  # (every chamber reachable from somewhere behind it)
                for j in sorted(prev_row, key=lambda _: rng.random()):
                    if net.connect(j, i, tries=6):
                        break
            for j in nxt:
                if rng.random() < 0.38 and net.connect(i, j):
                    links += 1
            for j in row:  # sideways: loops
                if j > i and rng.random() < 0.3 and net.connect(i, j):
                    links += 1
            if ri + 2 < len(rows_nodes) and rng.random() < 0.15:  # a long one, skipping a row
                j = rng.choice(rows_nodes[ri + 2])
                if net.connect(i, j):
                    links += 1
            if ri > 0 and rng.random() < 0.2:  # one back the way you came (tunnels that fold back)
                j = rng.choice(prev_row)
                if net.connect(i, j):
                    links += 1
    # the vertical pieces join their levels: as many of their ports as will go, to chambers near them
    for ri, row in enumerate(rows_nodes):
        for i in row:
            if not (net.nodes[i]["kind"].startswith("well") or net.nodes[i]["kind"] in ("chimney", "hub_pit")):
                continue
            near = [j for r_ in (ri - 1, ri + 1, ri - 2, ri + 2, ri) if 0 <= r_ < len(rows_nodes) for j in rows_nodes[r_] if j != i]
            for j in near:
                if not net.free_ports(net.nodes[i]):
                    break
                net.connect(i, j, tries=6)
    # every unused port: a sleeper skin, often after a dead-end drift
    for n in list(net.nodes):
        for k in net.free_ports(n):
            net.seal(n, k, dead_end=rng.random() < 0.5)
    return net, spine


# --- the BETA's routing graph (docs/maps/hive_tunnel_swarm.md) ------------------------------------------------------

SIZE_NAME = {"n": "cramped", "m": "usual", "w": "trunk"}


def _arc(cx, cz, rad, y, a0, a1, step=math.radians(20.0)):
    """Points round a circle (centre cx, cz; radius rad; height y) from angle a0 to a1 the short way, a0 excluded."""
    d = (a1 - a0 + math.pi) % (2.0 * math.pi) - math.pi
    n = max(1, int(math.ceil(abs(d) / step)))
    return [(cx + math.cos(a0 + d * k / n) * rad, y, cz + math.sin(a0 + d * k / n) * rad) for k in range(1, n + 1)]


def _inner(n, k):
    """A port's inner end: the floor at the chamber end of its stub bore (the kit's seg volume ending at the port), or the
    port drawn 0.6 bore radii into the chamber where there's no stub (the halls' and caverns' end ports)."""
    pc = n["pc"]
    kind = n["kind"]
    pu = P[kind]["ports"][k]["p"]
    for v in P[kind].get("vols", []):
        if v["t"] == "seg" and v.get("floor", True) and abs(v["b"][0] - pu[0]) < 0.05 and abs(v["b"][2] - pu[2]) < 0.05 \
                and abs(v["b"][1] - CY - pu[1]) < 0.05:
            return pc.xf((v["a"][0], v["a"][1] - CY, v["a"][2]))
    pt = n["ports"][k]
    return add(pt["p"], mul(heading(pt["yaw"]), -0.6 * R))


def _well(n):
    """A vertical piece's shaft: (centre x, z, radius, floor y, top y) in world metres (the lowest one with a floor)."""
    pc = n["pc"]
    best = None
    for v in P[n["kind"]].get("vols", []):
        if v["t"] == "well" and v.get("floor", True):
            c = pc.xf(v["c"])
            w = (c[0], c[2], v["r"] * R, c[1] + (v["y0"] - v["c"][1]) * R, c[1] + (v["y1"] - v["c"][1]) * R)
            if best is None or w[3] < best[3]:
                best = w
    return best


def _pit_leg(n, k):
    """A pit chamber's port to the ring round its hole (1.6 bore radii out, on the chamber's floor): [points], [modes]
    (0 floor, 1 a wall). The middle level's ports straight in; the lower one in to the lower shaft's wall and up it to the
    hole's rim; the upper one in to the upper shaft's wall, down it to the dome, out over the dome and down the
    chamber's wall to the floor."""
    pc = n["pc"]
    c = pc.O
    pt = n["ports"][k]["p"]
    an = math.atan2(pt[2] - c[2], pt[0] - c[0])

    def W(rk, y):
        return (c[0] + math.cos(an) * rk * R, y, c[2] + math.sin(an) * rk * R)
    ring = W(1.6, c[1])
    if abs(pt[1] - c[1]) < 0.5 * R:
        return [pt, ring], [0]
    if pt[1] < c[1]:  # (up the lower shaft's wall and over the hole's lip: the hole, 1.25 radii, is wider than the shaft)
        return [pt, W(1.06, pt[1]), W(1.06, c[1]), W(1.32, c[1]), ring], [0, 1, 1, 0]
    dome = c[1] + 2.3 * R
    return [pt, W(1.06, pt[1]), W(1.06, dome), W(1.85, dome), W(1.85, c[1]), ring], [0, 1, 1, 1, 0]


def _round_columns(n, a, b):
    """Points to put between a and b on a hall's floor so the way goes round its columns (the kit's solids): beside each
    column the straight line passes too near, its radius and 8 m out, on the line's side of it."""
    out = []
    pc = n["pc"]
    for s in P[n["kind"]].get("solids", []):
        c = pc.xf((s["c"][0], 0.0, s["c"][1]))
        cr = s["r"] * R + 8.0
        ab = sub(b, a)
        L2 = ab[0] * ab[0] + ab[2] * ab[2]
        if L2 < 1.0:
            continue
        t = ((c[0] - a[0]) * ab[0] + (c[2] - a[2]) * ab[2]) / L2
        if t <= 0.0 or t >= 1.0:
            continue
        q = add(a, mul(ab, t))
        off = (q[0] - c[0], 0.0, q[2] - c[2])
        d = math.hypot(off[0], off[2])
        if d >= cr:
            continue
        if d < 0.01:
            off, d = (-ab[2], 0.0, ab[0]), math.sqrt(L2)
        out.append((t, (c[0] + off[0] / d * cr, q[1], c[2] + off[2] / d * cr)))
    return [p for _, p in sorted(out)]


def graph(net):
    """The network as the BETA route it: VERTICES (every chamber's ports, every dead end's skin), EDGES (the bores
    between them: their floor centre line, radii and size; and each chamber's links between its own ports: across the
    floor, or up and down a shaft's wall, `climb`), the CHAMBERS, and the SPAWN points (the sleeper skins, the shafts'
    tops and bottoms) a mission can bring BETA in at. Read by scripts/tunnel_nav.gd."""
    verts, vid, edges, nodes, spawns = [], {}, [], [], []

    def plen(pts):
        return sum(length(sub(pts[i + 1], pts[i])) for i in range(len(pts) - 1))
    for i, n in enumerate(net.nodes):
        ids = []
        for k, pt in enumerate(n["ports"]):
            vid[(i, k)] = len(verts)
            ids.append(len(verts))
            verts.append({"p": r5(pt["p"]), "n": i})
        nd = {"id": n["id"], "kind": n["kind"], "c": r5(n["pc"].O), "ports": ids, "k": round(n["pc"].refine, 3)}
        w = _well(n) if (n["kind"].startswith("well") or n["kind"] in ("chimney", "hub_pit")) else None
        if w:
            nd["well"] = [round(x, 3) for x in w]
        nodes.append(nd)
    for t in net.tunnels:
        (ia, ka), eb = t["ends"]
        line = t["line"]
        a = vid[(ia, ka)]
        if eb is None:
            b = len(verts)
            verts.append({"p": r5(line[-1][0]), "n": -1})
        else:
            b = vid[tuple(eb)]
        pts = [p for p, _ in line]
        edges.append({"a": a, "b": b, "t": "bore", "size": t["size"], "rmin": round(min(r for _, r in line), 2),
                      "rmax": round(max(r for _, r in line), 2), "len": round(plen(pts), 2),
                      "pts": [r5(p) for p in pts], "rad": [round(r, 2) for _, r in line]})
    # the chambers' own links, every port to every other: across the floor between the ports' inner ends (a pit's round
    # its hole), or (a shaft, the chimney, a pit's levels) climbing the shaft's wall under the upper port's mouth
    for i, n in enumerate(net.nodes):
        ports = n["ports"]
        w = _well(n) if (n["kind"].startswith("well") or n["kind"] in ("chimney", "hub_pit")) else None
        for ka in range(len(ports)):
            for kb in range(ka + 1, len(ports)):
                A, B = ports[ka]["p"], ports[kb]["p"]
                pts, modes = [A], []
                climb = w is not None and abs(A[1] - B[1]) > 0.5 * R
                if n["kind"] == "hub_pit":  # its levels: each port's leg to a ring round the hole, the ring between
                    la, ma = _pit_leg(n, ka)
                    lb, mb = _pit_leg(n, kb)
                    c = n["pc"].O
                    aa = math.atan2(la[-1][2] - c[2], la[-1][0] - c[0])
                    ab = math.atan2(lb[-1][2] - c[2], lb[-1][0] - c[0])
                    arc = _arc(c[0], c[2], 1.6 * R, c[1], aa, ab)
                    pts = la + arc[:-1] + list(reversed(lb))
                    modes = ma + [0] * len(arc) + list(reversed(mb))
                    climb = any(m == 1 for m in modes)
                    edges.append({"a": vid[(i, ka)], "b": vid[(i, kb)], "t": "climb" if climb else "chamber", "node": i,
                                  "size": "m", "rmin": R, "rmax": R, "len": round(plen(pts), 2), "pts": [r5(p) for p in pts],
                                  "modes": modes})
                    continue
                if climb:
                    cx, cz, wr, y0, _ = w
                    rr = wr * 0.92
                    aa = math.atan2(A[2] - cz, A[0] - cx)
                    ab = math.atan2(B[2] - cz, B[0] - cx)

                    def W(an, y):
                        return (cx + math.cos(an) * rr, y, cz + math.sin(an) * rr)
                    pts.append(W(aa, A[1]))
                    modes.append(0)
                    if A[1] > B[1]:  # down under A's mouth, then round the wall's foot (or a shelf) to B
                        pts.append(W(aa, B[1]))
                        modes.append(1)
                        arc = _arc(cx, cz, rr, B[1], aa, ab)
                        pts += arc
                        modes += [0 if abs(B[1] - y0) < 1.0 else 1] * len(arc)
                    else:  # round to under B's mouth, then up
                        arc = _arc(cx, cz, rr, A[1], aa, ab)
                        pts += arc
                        modes += [0 if abs(A[1] - y0) < 1.0 else 1] * len(arc)
                        pts.append(W(ab, B[1]))
                        modes.append(1)
                else:
                    ia_, ib_ = _inner(n, ka), _inner(n, kb)
                    for q in (ia_, ib_):
                        if length(sub(q, pts[-1])) > 0.5:
                            pts += _round_columns(n, pts[-1], q)  # (a hall's columns: the way goes round them)
                            pts.append(q)
                            modes += [0] * (len(pts) - 1 - len(modes))
                pts.append(B)
                modes.append(0)
                edges.append({"a": vid[(i, ka)], "b": vid[(i, kb)], "t": "climb" if climb else "chamber", "node": i,
                              "size": "m", "rmin": R, "rmax": R, "len": round(plen(pts), 2), "pts": [r5(p) for p in pts],
                              "modes": modes})
    # where BETA can come in: every sleeper skin (a dead-end drift's far end, or across a chamber's port) and the tops and
    # bottoms of the vertical pieces (out of a shaft, down the chimney)
    for s in net.skins:
        if s["tunnel"] is not None:
            v = edges[s["tunnel"]]["b"]
            kind = "skin_drift"
        else:
            v = vid[(s["node"], s["port"])]
            kind = "skin_port"
        spawns.append({"kind": kind, "v": v, "p": r5(s["p"]), "dir": r5(mul(heading(s["yaw"]), -1.0)),
                       "node": s["node"], "k": round(net.refine_at(s["p"]), 3)})
    for i, n in enumerate(net.nodes):
        if not (n["kind"].startswith("well") or n["kind"] in ("chimney", "hub_pit")):
            continue
        ks = sorted(range(len(n["ports"])), key=lambda k: n["ports"][k]["p"][1])
        for kind, k in (("shaft_bottom", ks[0]), ("shaft_top", ks[-1])):
            pt = n["ports"][k]
            spawns.append({"kind": kind, "v": vid[(i, k)], "p": r5(pt["p"]), "dir": r5(mul(heading(pt["yaw"]), -1.0)),
                           "node": i, "piece": n["kind"]})
    return {"_doc": "The BETA's routing graph (scripts/tunnel_nav.gd, docs/maps/hive_tunnel_swarm.md). verts: {p: floor point, "
                    "n: its chamber (-1: a dead end's skin)}. edges: {a, b: verts; t: bore | chamber (across a chamber's floor) | "
                    "climb (up or down a shaft's wall: the climbing kinds only); size n cramped / m usual / w trunk; rmin, rmax: "
                    "the bore's least and greatest radius along it (what may pass: a kind's own need, tunnel_nav.gd KIND_NEED); "
                    "len; pts: the floor centre line; rad: the bore's radius at each point (bores); modes: per stretch 0 floor, "
                    "1 a shaft's wall (chamber links)}. nodes: the chambers ({id, kind, c, ports, well: [x, z, r, floor y, top y]}). "
                    "spawns: {kind: skin_drift | skin_port | shaft_top | shaft_bottom, v, p, dir: out into the open}.",
            "sizes": {k: {"name": SIZE_NAME[k], "r": round(R * SIZE_K[k], 2)} for k in SIZE_K},
            "verts": verts, "edges": edges, "nodes": nodes, "spawns": spawns}


# --- output -------------------------------------------------------------------------------------------------------

def r5(v):
    return [round(x, 3) for x in v]


def vol_world(pc, v):
    t = v["t"]
    floor = v.get("floor", True)
    S = pc.S
    if t == "seg":
        out = {"t": "seg", "a": r5(pc.xf(v["a"])), "b": r5(pc.xf(v["b"])), "r": round(v["r"] * S, 3), "floor": floor}
        if "r2" in v:
            out["r2"] = round(v["r2"] * S, 3)
        out["rw"] = round(v.get("rw", 1.0) * v["r"] * S, 3)  # (the walls' radius at a; at b in the same ratio)
        return out
    if t == "room":
        out = {"t": "room", "c": r5(pc.xf(v["c"])), "r": round(v["r"] * S, 3), "h": round(v["h"] * S, 3), "floor": floor}
        if "hole" in v:
            out["hole"] = round(v["hole"] * S, 3)
        return out
    if t == "vault":
        return {"t": "vault", "c": r5(pc.xf(v["c"])), "yaw": round(pc.yaw, 3), "w": round(v["w"] * S, 3), "l": round(v["l"] * S, 3),
                "h": round(v["h"] * S, 3), "floor": floor}
    if t == "well":
        c = pc.xf(v["c"])
        out = {"t": "well", "c": r5(c), "r": round(v["r"] * R, 3), "y0": round(c[1] + v["y0"] * R - v["c"][1] * R, 3),
               "y1": round(c[1] + v["y1"] * R - v["c"][1] * R, 3), "floor": floor}
        if "rf" in v:
            out["rf"] = round(v["rf"] * R, 3)  # (its floor's radius, where it differs from the walls': a pit's hole)
        return out
    raise ValueError(t)


def write(net, spine, seed):
    pieces, vols, solids, lights = [], [], [], []
    tris = 0
    for pc in net.pieces:
        mesh = "%s_%s" % (pc.mesh, pc.tier)
        pieces.append({"m": mesh, "x": r5(pc.X), "y": r5(pc.Y), "z": r5(pc.Z), "o": r5(pc.O), "k": round(pc.refine, 3)})
        tris += KIT["tris"].get(mesh + "_lod0", 0)
        d = P[pc.kind]
        for v in d.get("vols", []):
            vols.append(vol_world(pc, v))
        for s in d.get("solids", []):
            c = pc.xf((s["c"][0], 0.0, s["c"][1]))
            solids.append({"c": [round(c[0], 3), round(c[2], 3)], "y0": round(c[1], 3), "y1": round(c[1] + 4.0 * R, 3), "r": round(s["r"] * R, 3)})
        lights_ok = pc.kind in ("hall", "main_shaft", "chimney", "hub_pit", "cavern_l") or pc.kind.startswith("well") or \
            (pc.kind.startswith("hub") and pc.tier != "outer")
        if lights_ok:
            for li in d.get("lights", []):
                lights.append({"p": r5(pc.xf(li["p"])), "range": round(li["range"] * R, 1), "k": round(pc.refine, 3),
                               "kind": "shaft" if pc.kind == "main_shaft" else "glow"})
        if pc.kind == "gate":
            lights.append({"p": r5(pc.xf(d["sun"]["p"])), "range": round(d["sun"]["range"] * R, 1), "k": 0.0, "kind": "daylight"})
    # the named points
    pts = {}
    g = net.nodes[0]
    gy = g["pc"].yaw
    ex = add(g["ports"][0]["p"], mul(heading(gy), 0.9 * R))
    pts["gate_mouth"] = {"x": round(ex[0], 2), "z": round(ex[2], 2), "y": round(ex[1], 2), "yaw": round(gy, 2), "role": "tunnel"}
    pts["gate_look_back"] = dict(pts["gate_mouth"], yaw=round(wrap(gy + 180.0), 2))
    halls = [n for n in net.nodes if n["kind"] == "hall"]
    for k, n in enumerate(halls):
        pc = n["pc"]
        ent = pc.xf((0, 0, -0.9))
        pts["hall_%d" % (k + 1)] = {"x": round(ent[0], 2), "z": round(ent[2], 2), "y": round(ent[1], 2), "yaw": round(pc.yaw, 2), "role": "tunnel"}
        side = pc.xf((-3.2, 0, -9.0))
        pts["hall_%d_wide" % (k + 1)] = {"x": round(side[0], 2), "z": round(side[2], 2), "y": round(side[1], 2),
                                          "yaw": round(wrap(pc.yaw + 160.0), 2), "role": "tunnel"}
    hubs = sorted([n for n in net.nodes if n["kind"].startswith("hub")], key=lambda n: -n["links"])
    for k, n in enumerate(hubs[:2]):
        pc = n["pc"]
        used = [p for p in n["ports"] if p["used"]]
        p0 = used[0]
        at = add(p0["p"], mul(heading(p0["yaw"]), -0.3 * R))
        pts["junction_%d" % (k + 1)] = {"x": round(at[0], 2), "z": round(at[2], 2), "y": round(at[1], 2), "yaw": round(wrap(p0["yaw"] + 180.0), 2),
                                         "role": "tunnel", "links": n["links"]}
    shaft = [n for n in net.nodes if n["kind"] == "main_shaft"][0]
    sp = shaft["ports"][0]
    at = add(sp["p"], mul(heading(sp["yaw"]), -0.75 * R))
    pts["shaft_rim"] = {"x": round(at[0], 2), "z": round(at[2], 2), "y": round(at[1], 2), "yaw": round(wrap(sp["yaw"] + 180.0), 2), "role": "tunnel"}
    def put(name, at, yaw, cam=False, **kw):
        # (cam: a camera's reference, not a place to stand: its height is "level", not a floor's "y")
        pts[name] = dict({"x": round(at[0], 2), "z": round(at[2], 2), ("level" if cam else "y"): round(at[1], 2), "yaw": round(wrap(yaw), 2),
                          "role": "tunnel"}, **kw)
    for n in net.nodes:
        if n["kind"].startswith("well") and "well_top" not in pts:
            tp = n["ports"][1]
            put("well_top", add(tp["p"], mul(heading(tp["yaw"]), -0.2 * R)), tp["yaw"] + 180.0)
        if n["kind"] == "chimney" and "chimney_base" not in pts:
            pc = n["pc"]
            b0 = n["ports"][0]
            put("chimney_base", add(b0["p"], mul(heading(b0["yaw"]), -1.0 * R)), b0["yaw"] + 180.0)
            put("chimney_c", pc.O, 0.0, top=round(pc.O[1] + P["chimney"]["h"] * R, 2), cam=True)
        if n["kind"] == "hub_pit" and "pit" not in pts:
            pc = n["pc"]
            used = [q for q in n["ports"][:3] if q["used"]] or n["ports"][:1]
            put("pit", add(used[0]["p"], mul(heading(used[0]["yaw"]), -0.4 * R)), used[0]["yaw"] + 180.0)
            put("pit_c", pc.O, 0.0, cam=True)
        if n["kind"] == "cavern_l" and "cavern" not in pts:
            pc = n["pc"]
            put("cavern", pc.xf((0, 0, -0.8)), pc.yaw)
            put("cavern_c", pc.xf((0, 0, -P["cavern_l"]["size"][1] * 0.5)), pc.yaw, w=round(P["cavern_l"]["size"][0] * R, 1), cam=True)
    # a drift of each size, in the middle tier where there is one: the middle of the longest
    for size, name in [("m", "mid_drift"), ("n", "narrow"), ("w", "wide")]:
        best = None
        for t in net.tunnels:
            if t.get("size", "m") != size:
                continue
            a, b = t["segs"][-1][0], t["segs"][-1][1]
            mid = mul(add(a, b), 0.5)
            k = net.refine_at(mid)
            score = t["len"] + (2000.0 if 0.33 < k < 0.6 else 0.0)
            if best is None or score > best[0]:
                best = (score, a, b, t["segs"][-1][2])
        if best:
            _, a, b, rr = best
            mid = mul(add(a, b), 0.5)
            put(name, (mid[0], mid[1] - CY * rr, mid[2]), bearing(sub(b, a)), r=round(R * SIZE_K[size], 1))
    total_len = sum(t["len"] for t in net.tunnels)
    stats = {"seed": seed, "pieces": len(pieces), "tunnels": len(net.tunnels), "nodes": len(net.nodes),
             "dead_ends": sum(1 for t in net.tunnels if t["ends"][1] is None),
             "skins": sum(1 for p in net.pieces if p.kind == "skin"), "drift_km": round(total_len / 1000.0, 2),
             "tris_lod0_all": tris, "vols": len(vols), "lights": len(lights),
             "halls": len(halls), "wells": sum(1 for n in net.nodes if n["kind"].startswith("well")),
             "climbing": sum(1 for t in net.tunnels if t["grade"] > 2.0), "steep": sum(1 for t in net.tunnels if abs(t["grade"]) > 18.0),
             "sizes": {k: sum(1 for t in net.tunnels if t.get("size", "m") == k) for k in ("n", "m", "w")},
             "kinds": {k: sum(1 for n in net.nodes if n["kind"] == k) for k in sorted(set(n["kind"] for n in net.nodes))},
             "levels_m": [round(min(n["pc"].O[1] for n in net.nodes)), round(max(n["pc"].O[1] for n in net.nodes))],
             "spine": [net.nodes[i]["id"] for i in spine]}
    layout = {"_doc": "Generated by tools/gen_hive_tunnels.py from the kit's manifest (assets/hive/hive_tunnel_kit.json): do not edit "
                      "by hand. World metres (x east, y up, z south). pieces: m the mesh (<piece>_<tier>, LODs _lod0/_lod1 in "
                      "assets/hive/hive_tunnel_kit.glb), x/y/z the basis columns (scaled, sheared), o the origin, k the refinement "
                      "(0 bare rock .. 1 most alien). vols: the free space (seg: a bore between two centres, its floor "
                      "0.6 r under them; room: a junction chamber; vault: a hall; well: a shaft). caps: walls across a bore's end (the sleeper "
                      "skins, the main shaft's lip). solids: columns.",
              "seed": seed, "R": R, "gate": GATE, "kit": "res://assets/hive/hive_tunnel_kit.glb",
              "pieces": pieces, "vols": vols, "caps": net.caps, "solids": solids, "lights": lights, "stats": stats,
              "graph": graph(net)}
    with open(os.path.join(ROOT, "data", "zones", "hive_tunnels_layout.json"), "w", encoding="utf8") as f:
        json.dump(layout, f, separators=(",", ":"))
    with open(os.path.join(ROOT, "data", "zones", "hive_tunnels_points.json"), "w", encoding="utf8") as f:
        json.dump({"_doc": "Generated by tools/gen_hive_tunnels.py: the tunnel map's named points (y: the floor).", "waypoints": pts}, f, indent=1)
    return layout


def diagram(net, out_dir):
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    from matplotlib.colors import LinearSegmentedColormap
    os.makedirs(out_dir, exist_ok=True)
    cm = LinearSegmentedColormap.from_list("depth", ["#8a7a62", "#6d7176", "#c9c6b8"])
    fig, (ax, ax2) = plt.subplots(2, 1, figsize=(13, 15), gridspec_kw={"height_ratios": [3, 1.2]})
    fig.patch.set_facecolor("#1b1b1d")
    for a in (ax, ax2):
        a.set_facecolor("#232326")
        a.tick_params(colors="#bbbbbb")
        for s in a.spines.values():
            s.set_color("#555555")
    ys = [sg[0][1] for t in net.tunnels for sg in t["segs"]]
    y0, y1 = min(ys), max(ys)
    for t in net.tunnels:
        for a, b, rr in t["segs"]:
            k = net.refine_at(mul(add(a, b), 0.5))
            ax.plot([a[0], b[0]], [a[2], b[2]], color=cm(k), lw=rr / 9.0, solid_capstyle="round", zorder=2 + (a[1] - y0) / (y1 - y0 + 1))
            fa, fb = net.progress(a) * net.F, net.progress(b) * net.F
            ax2.plot([fa, fb], [a[1] - CY * rr, b[1] - CY * rr], color=cm(k), lw=rr / 12.0)
    for n in net.nodes:
        c = n["pc"].O
        kind = n["kind"]
        mk = {"hall": ("s", 120, "#e6e1cf"), "main_shaft": ("o", 260, "#e9f0e0"), "gate": ("^", 160, "#d7b98a"),
              "chimney": ("D", 140, "#cfd8d2"), "hub_pit": ("h", 90, "#cfd8d2"), "cavern_l": ("s", 80, "#a99f8c"),
              "cavern_s": ("s", 45, "#a99f8c")}.get(kind, ("D", 60, "#9fb0a3") if kind.startswith("well") else ("o", 40, "#b6b6ae"))
        if kind in ("hall", "cavern_s", "cavern_l"):
            c = n["pc"].xf((0, 0, -P[kind]["size"][1] * 0.5))
        ax.scatter([c[0]], [c[2]], marker=mk[0], s=mk[1], c=mk[2], zorder=10, edgecolors="#111111")
        f = net.progress(c) * net.F
        ax2.scatter([f], [c[1]], marker=mk[0], s=mk[1] * 0.6, c=mk[2], zorder=10, edgecolors="#111111")
        if kind in ("hall", "main_shaft", "gate", "chimney", "hub_pit", "cavern_l") or kind.startswith("well"):
            label = {"hall": "hall", "main_shaft": "main shaft (rim)", "gate": "gate g05", "chimney": "chimney 300 m",
                     "hub_pit": "pit chamber", "cavern_l": "cavern"}.get(kind) or "shaft %d m" % int(P[kind]["h"] * R)
            ax.annotate(label, (c[0], c[2]), xytext=(8, 6), textcoords="offset points", color="#dddddd", fontsize=9, zorder=11)
    for p in net.pieces:
        if p.kind == "skin":
            ax.scatter([p.O[0]], [p.O[2]], marker="x", s=22, c="#c25b4a", zorder=9, lw=1.2)
    ax.set_aspect("equal")
    ax.invert_yaxis()
    ax.set_title("THE HIVE: TUNNELS (seed %d), top view: x east, z south (north up), m. Colour: bare rock -> machined -> alien; "
                 "width: the bore's size. x: sleeper skins" % net.seed, color="#eeeeee", fontsize=11)
    ax2.set_title("side view: depth (floor y, m; the plain is +285) against the distance in from the gate", color="#eeeeee", fontsize=11)
    ax2.axhline(285.0, color="#777777", lw=0.8, ls="--")
    ax2.text(50, 290, "the plain", color="#999999", fontsize=8)
    fig.tight_layout()
    path = os.path.join(out_dir, "layout_diagram.png")
    fig.savefig(path, dpi=90, facecolor=fig.get_facecolor())
    print("diagram:", path)
    side_view(net, out_dir, cm)


def side_view(net, out_dir, cm):
    """The levels: every tunnel and chamber against the distance in and the depth, the vertical pieces drawn as the
    columns they are, the depths labelled."""
    import matplotlib.pyplot as plt
    fig, ax = plt.subplots(1, 1, figsize=(16, 7.5))
    fig.patch.set_facecolor("#1b1b1d")
    ax.set_facecolor("#232326")
    ax.tick_params(colors="#bbbbbb")
    for sp_ in ax.spines.values():
        sp_.set_color("#555555")
    for t in net.tunnels:
        for a, b, rr in t["segs"]:
            k = net.refine_at(mul(add(a, b), 0.5))
            fa, fb = net.progress(a) * net.F, net.progress(b) * net.F
            ax.plot([fa, fb], [a[1] - CY * rr, b[1] - CY * rr], color=cm(k), lw=max(1.0, rr / 7.0), solid_capstyle="round", alpha=0.9)
    for n in net.nodes:
        pc = n["pc"]
        kind = n["kind"]
        c = pc.O
        f = net.progress(c) * net.F
        if kind == "chimney" or kind.startswith("well"):
            h = P[kind]["h"] * R
            ax.add_patch(plt.Rectangle((f - 35, c[1]), 70, h, color="#cfd8d2", alpha=0.55, zorder=5))
            ax.annotate("chimney (%d m)" % h if kind == "chimney" else "shaft %d m" % h, (f, c[1] + h), xytext=(4, 4),
                        textcoords="offset points", color="#dddddd", fontsize=8)
        elif kind == "hub_pit":
            ax.add_patch(plt.Rectangle((f - 30, c[1] - 4.5 * R), 60, 9.5 * R, color="#cfd8d2", alpha=0.35, zorder=5))
            ax.annotate("pit chamber", (f, c[1]), xytext=(4, -12), textcoords="offset points", color="#dddddd", fontsize=8)
        elif kind in ("hall", "cavern_s", "cavern_l"):
            w, l_, h = P[kind]["size"]
            cc = pc.xf((0, 0, -l_ * 0.5))
            fc = net.progress(cc) * net.F
            ax.add_patch(plt.Rectangle((fc - l_ * R * 0.5, cc[1]), l_ * R, h * R, color="#e6e1cf" if kind == "hall" else "#a99f8c",
                                       alpha=0.5, zorder=5))
            ax.annotate(kind.replace("_s", " (small)").replace("_l", " (large)"), (fc, cc[1] + h * R), xytext=(2, 3),
                        textcoords="offset points", color="#dddddd", fontsize=8)
        elif kind == "main_shaft":
            ax.add_patch(plt.Rectangle((f - 100, c[1] - 16 * R), 200, 34 * R, color="#e9f0e0", alpha=0.25, zorder=4))
            ax.annotate("main shaft (its rim: the end of this build)", (f, c[1]), xytext=(-330, -30), textcoords="offset points",
                        color="#eeeeee", fontsize=9)
        else:
            ax.scatter([f], [c[1]], s=30 if kind != "gate" else 120, c="#b6b6ae" if kind != "gate" else "#d7b98a",
                       marker="o" if kind != "gate" else "^", zorder=6, edgecolors="#111111")
    for y in range(-400, 300, 100):
        ax.axhline(y, color="#3a3a3e", lw=0.6, zorder=0)
        ax.text(net.F + 40, y, "%+d m (%d m down)" % (y, 285 - y), color="#888888", fontsize=8, va="center")
    ax.axhline(285.0, color="#888888", lw=0.9, ls="--")
    ax.text(30, 292, "the plain (+285 m)", color="#aaaaaa", fontsize=8)
    ax.set_xlim(-100, net.F + 400)
    ax.set_xlabel("distance in from gate g05 toward the monument (m)", color="#bbbbbb")
    ax.set_ylabel("height (m)", color="#bbbbbb")
    ax.set_title("THE HIVE: TUNNELS (seed %d), the levels: side view. Line width: the bore's size (cramped / usual / trunk)" % net.seed,
                 color="#eeeeee", fontsize=11)
    fig.tight_layout()
    path = os.path.join(out_dir, "side_view_levels.png")
    fig.savefig(path, dpi=90, facecolor=fig.get_facecolor())
    print("side view:", path)


def main():
    seed = 1616
    out = None
    for a in sys.argv[1:]:
        if a.startswith("--seed="):
            seed = int(a[7:])
        elif a.startswith("--diagram="):
            out = a[10:]
    net, spine = generate(seed)
    lay = write(net, spine, seed)
    print(json.dumps(lay["stats"], indent=1))
    if out:
        diagram(net, out)


if __name__ == "__main__":
    main()
