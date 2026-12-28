#!/usr/bin/env python3
"""Split a big GDScript file into an inheritance chain of layer scripts, with no behaviour change.

    big.gd (leaf, keeps class_name and anything unassigned)
      extends "res://scripts/big_<layerN>.gd"
        ... extends "res://scripts/big_<layer1>.gd"
              extends <the original base class>

Every top-level declaration is moved verbatim (doc comments and annotations travel with it).
Godot resolves members up the chain, so callers (Big.CONST, Big.static_fn(), node.method())
keep working. A lower layer may NOT name anything that lives in a higher layer (Godot reports
that as a parse error: 'not found in base self'), so this tool checks that before writing.

Usage:
  split_gd.py inspect scripts/big.gd                 # list top-level decls with line ranges
  split_gd.py plan    scripts/big.gd plan.json       # check a plan, print violations, write nothing
  split_gd.py apply   scripts/big.gd plan.json       # check, then write the layer files atomically

plan.json: {"layers": [{"suffix": "state", "doc": "...", "take": ["vars", "consts", ...],
                         "names": ["fn_a", "fn_b"], "prefixes": ["_fx_"], "ranges": [[120, 480]]}, ...]}
  layers are listed bottom (closest to the engine class) first.
  take: kinds to pull wholesale: vars consts enums signals classes funcs static_funcs
  names: exact declaration names; prefixes: name prefixes; ranges: 1-based inclusive line ranges
  (a decl is taken when its first line falls inside a range).
  "exclude": [...] names a layer must not take even if its ranges/prefixes match.
  "rest": true on one layer takes every function no other layer (or "leaf") claimed.
  "leaf": {"names": [...], "prefixes": [...]} pins declarations to the leaf file (claimed first).
  "resolve": true at the top level auto-fixes order: unpinned callees sink to their lowest user,
  callers of pinned (explicitly named) callees are raised to the pinned layer.
  "auto_state": true on the first layer pulls every var/const/enum/signal/inner class that any
  lower-or-equal layer needs, plus all of them if "take" lists the kind.
"""
import json, os, re, sys, tempfile

KINDS = ("var", "const", "enum", "signal", "class", "func", "static_func")
IDENT = re.compile(r"[A-Za-z_][A-Za-z0-9_]*")


class Decl:
    def __init__(self, kind, name, start, lines):
        self.kind, self.name, self.start, self.lines = kind, name, start, lines  # start 1-based
        self.refs = set()

    @property
    def end(self):
        return self.start + len(self.lines) - 1


def strip_code(line, state):
    """Return code with strings/comments blanked; state carries an open triple-quote."""
    out, i, n = [], 0, len(line)
    while i < n:
        if state["tq"]:
            q = state["tq"]
            if len(q) == 3:
                j = line.find(q, i)
            else:  # a plain string left open across a raw newline
                j = i
                while j < n and line[j] != q:
                    j += 2 if line[j] == "\\" else 1
                j = j if j < n else -1
            if j < 0:
                return "".join(out)
            i = j + len(q)
            state["tq"] = None
            out.append(" ")
            continue
        c = line[i]
        if c == "#":
            break
        if line.startswith('"""', i) or line.startswith("'''", i):
            state["tq"] = line[i:i + 3]
            i += 3
            continue
        if c in "\"'":
            q = c
            i += 1
            while i < n and line[i] != q:
                i += 2 if line[i] == "\\" else 1
            if i >= n:
                state["tq"] = q
            i += 1
            out.append(" \"\" ")
            continue
        # &"name" / ^"path" literals are handled by the string branch on the next char
        out.append(c)
        i += 1
    return "".join(out)


HEAD = re.compile(r"^(?:@\w+(?:\([^)]*\))?\s+)*(static\s+func|static\s+var|func|var|const|enum|signal|class)\s+([A-Za-z_]\w*)?")


def parse(path):
    with open(path, encoding="utf-8") as f:
        text = f.read()
    if "\r\n" in text:
        raise SystemExit("CRLF line endings in %s: not handled" % path)
    raw = text.split("\n")
    trailing_nl = text.endswith("\n")
    if trailing_nl:
        raw = raw[:-1]
    header, decls, pending = [], [], []  # pending: comment/annotation/blank lines awaiting a decl
    cur = None
    depth = 0
    st = {"tq": None}
    i = 0
    for idx, line in enumerate(raw):
        lno = idx + 1
        in_tq = st["tq"] is not None
        code = strip_code(line, st)
        top = (not in_tq) and depth == 0 and line[:1] not in (" ", "\t") and line.strip() != ""
        if top:
            s = line.strip()
            m = HEAD.match(s)
            if m:
                kw = m.group(1).split()
                kind = "static_func" if kw == ["static", "func"] else ("var" if kw[-1] == "var" else kw[-1])
                name = m.group(2) or ("enum@%d" % lno)
                if not decls and any(l.strip() == "" for l in pending):
                    # the file's own doc block (separated from the first decl by a blank line) stays in the header
                    cut = max(i for i, l in enumerate(pending) if l.strip() == "") + 1
                    header.extend(pending[:cut])
                    pending = pending[cut:]
                # attach trailing pending comments/annotations (not blank-separated header)
                cur = Decl(kind, name, lno - len(pending), pending + [line])
                pending = []
                decls.append(cur)
            elif s.startswith("#") or (s.startswith("@") and not m):
                # comment or a standalone annotation line: belongs to the next decl
                if cur is None and not decls and (s.startswith("extends") or s.startswith("class_name")):
                    header.append(line)
                else:
                    pending.append(line)
                    cur = None
            elif s.startswith("extends") or s.startswith("class_name") or s.startswith("@tool") or s.startswith("@icon") or s.startswith("@static_unload"):
                header.extend(pending)
                pending = []
                header.append(line)
                cur = None
            else:
                raise SystemExit("%s:%d: unrecognised top-level line: %r" % (path, lno, s[:80]))
        else:
            if line.strip() == "" and depth == 0 and not in_tq:
                pending.append(line)
            elif cur is not None:
                cur.lines.extend(pending)
                pending = []
                cur.lines.append(line)
            else:
                pending.append(line)
        for ch in code:
            if ch in "([{":
                depth += 1
            elif ch in ")]}":
                depth -= 1
        if cur is not None:
            cur._code = getattr(cur, "_code", []) + [code]
    # leading comment block before the first decl that is not attached (file doc) -> header
    tail = pending
    names = {d.name for d in decls}
    for d in decls:
        toks = set()
        for c in getattr(d, "_code", []):
            for mt in IDENT.finditer(c):
                j = mt.start() - 1
                while j >= 0 and c[j] in " 	":
                    j -= 1
                if j >= 0 and c[j] == ".":
                    continue  # obj.name: an attribute of something else, not a name in this script
                toks.add(mt.group(0))
        d.refs = (toks & names) - {d.name}
        if d.kind == "class":  # an inner class's own members shadow the outer ones
            own = set(re.findall(r"^\s+(?:static\s+)?(?:func|var|const|signal)\s+([A-Za-z_]\w*)", "\n".join(d.lines), re.M))
            d.refs -= own
    # header: everything up to the first decl that wasn't consumed
    return header, decls, tail, trailing_nl, raw


def inspect(path):
    header, decls, tail, _, _ = parse(path)
    for d in decls:
        print("%5d-%5d %-11s %s" % (d.start, d.end, d.kind, d.name))
    print("%d decls; header %d lines; tail %d lines" % (len(decls), len(header), len(tail)))


def head_line(d):
    for k, l in enumerate(d.lines):
        s = l.strip()
        if s and not s.startswith("#") and HEAD.match(s):
            return d.start + k
    return d.start


def assign2(decls, plan):
    """Assign each decl to a layer index; leaf = len(layers)."""
    layers = plan["layers"]
    leaf = len(layers)
    out = {}
    lf = plan.get("leaf", {})
    for d in decls:
        if d.name in lf.get("names", []) or (lf.get("prefixes") and d.name.startswith(tuple(lf["prefixes"]))):
            out[d.name] = leaf
    for li, L in sorted(enumerate(layers), key=lambda t: 1 if t[1].get("rest") else 0):
        if L.get("rest"):
            for d in decls:
                if d.name not in out and d.name in L.get("names", []):
                    out[d.name] = li
            for d in decls:
                if d.name not in out and (d.kind in ("func", "static_func") or L.get("rest") == "all"):
                    out[d.name] = li
            continue
        take = set(L.get("take", []))
        names = set(L.get("names", []))
        prefixes = tuple(L.get("prefixes", []))
        ranges = L.get("ranges", [])
        for d in decls:
            if d.name in out:
                continue
            kindkey = {"var": "vars", "const": "consts", "enum": "enums", "signal": "signals",
                       "class": "classes", "func": "funcs", "static_func": "static_funcs"}[d.kind]
            h = head_line(d)
            if d.name in L.get("exclude", []):
                continue
            if (kindkey in take or d.name in names or (prefixes and d.name.startswith(prefixes))
                    or any(a <= h <= b for a, b in ranges)):
                out[d.name] = li
    for d in decls:
        out.setdefault(d.name, leaf)
    if plan.get("resolve"):
        resolve(decls, out, plan)
    # auto_state: pull state that lower layers need down into layer 0
    if layers and layers[0].get("auto_state"):
        changed = True
        while changed:
            changed = False
            for d in decls:
                if d.kind in ("var", "const", "enum", "signal", "class"):
                    need = min([out[e.name] for e in decls if d.name in e.refs] + [out[d.name]])
                    if need < out[d.name]:
                        out[d.name] = 0
                        changed = True
    return out


def pinned_names(plan):
    pins = set(plan.get("leaf", {}).get("names", []))
    for L in plan["layers"]:
        pins.update(L.get("names", []))
    return pins


def resolve(decls, out, plan):
    """Fix layer-order violations: a movable callee sinks to its lowest user; a pinned callee
    (named explicitly in the plan) pulls its caller up instead. Deterministic."""
    pins = pinned_names(plan)
    by = {d.name: d for d in decls}
    moved_down, moved_up = 0, 0
    rest_li = {i for i, L in enumerate(plan["layers"]) if L.get("rest")}
    floaters = {d.name for d in decls if out[d.name] in rest_li and d.name not in pins} if plan.get("resolve") == "anchor" else set()
    # minl: the lowest layer each declaration can live in, given the pinned names it needs (transitively)
    minl = {n: 0 for n in out}
    for n in pins:
        if n in out:
            minl[n] = out[n]
    for _ in range(100):
        ch = False
        for d in decls:
            m = max([minl[r] for r in d.refs] + [minl[d.name]]) if d.name not in pins else minl[d.name]
            if m != minl[d.name]:
                minl[d.name] = m
                ch = True
        if not ch:
            break
    went = {}
    for _ in range(400):
        changed = False
        for d in decls:
            for r in sorted(d.refs):
                if out[r] <= out[d.name]:
                    continue
                if floaters and d.name in floaters:  # a floating caller rises to what it needs
                    out[d.name] = out[r]
                    moved_up += 1
                    went.setdefault(d.name, set()).add("up")
                    if len(went[d.name]) == 2:
                        floaters.discard(d.name)  # caught between two anchors: anchors move instead
                elif floaters and r in floaters:  # a floating callee sinks to its user
                    out[r] = out[d.name]
                    moved_down += 1
                    went.setdefault(r, set()).add("down")
                    if len(went[r]) == 2:
                        floaters.discard(r)
                elif r in pins and d.name not in pins:
                    out[d.name] = out[r]
                    moved_up += 1
                elif r not in pins:
                    # sink the callee, but never below the pinned things it needs (then raise the caller)
                    nr = max(out[d.name], minl.get(r, 0))
                    out[r] = nr
                    moved_down += 1
                    if nr > out[d.name] and d.name not in pins:
                        out[d.name] = nr
                        moved_up += 1
                else:
                    continue  # pinned -> pinned: left for check() to report
                changed = True
        if not changed:
            break
    print("resolve: %d callees sunk, %d callers raised" % (moved_down, moved_up))


def check(decls, out, names_by_layer):
    bad = []
    by = {d.name: d for d in decls}
    for d in decls:
        for r in d.refs:
            if out[r] > out[d.name]:
                bad.append((d.name, out[d.name], r, out[r]))
    # duplicate names (e.g. two enums) would collide
    seen = {}
    for d in decls:
        if d.name in seen:
            bad.append((d.name, -1, "DUPLICATE", -1))
        seen[d.name] = 1
    return bad


def run(path, planfile, write):
    header, decls, tail, trailing_nl, raw = parse(path)
    with open(planfile, encoding="utf-8") as f:
        plan = json.load(f)
    layers = plan["layers"]
    out = assign2(decls, plan)
    bad = check(decls, out, None)
    labels = [L["suffix"] for L in layers] + ["LEAF"]
    counts = [0] * (len(layers) + 1)
    for d in decls:
        counts[out[d.name]] += len(d.lines)
    for i, lab in enumerate(labels):
        print("layer %d %-14s %6d lines" % (i, lab, counts[i]))
    if bad:
        print("VIOLATIONS (lower layer names something higher up):")
        agg = {}
        for a, la, r, lr in bad:
            agg.setdefault((labels[la] if la >= 0 else "?", labels[lr] if lr >= 0 else "?"), []).append("%s -> %s" % (a, r))
        for k, v in agg.items():
            print("  %s needs %s: %d, e.g. %s" % (k[0], k[1], len(v), "; ".join(v[:12])))
        return 1
    # sanity: every original line is accounted for exactly once
    total = len(header) + sum(len(d.lines) for d in decls) + len(tail)
    if total != len(raw):
        print("LINE ACCOUNTING MISMATCH %d vs %d" % (total, len(raw)))
        return 1
    stem0 = os.path.splitext(os.path.basename(path))[0]
    clash = [L["suffix"] for L in layers if os.path.exists(os.path.join(os.path.dirname(os.path.abspath(path)), "%s_%s.gd" % (stem0, L["suffix"])))]
    if clash and not write:
        print("NAME CLASH: these layer files already exist: %s" % ", ".join("%s_%s.gd" % (stem0, c) for c in clash))
        return 1
    if not write:
        print("plan OK")
        return 0
    base_dir = os.path.dirname(os.path.abspath(path))
    stem = os.path.splitext(os.path.basename(path))[0]
    res_dir = plan.get("res_dir", "res://scripts")
    ext_line = next((l for l in header if l.strip().startswith("extends")), None)
    if ext_line is None:
        raise SystemExit("no extends line")
    tool_lines = [l for l in header if l.strip().startswith("@tool")]
    files = {}
    prev_ext = ext_line.strip()
    for i, L in enumerate(layers):
        fname = "%s_%s.gd" % (stem, L["suffix"])
        body = [l for d in decls if out[d.name] == i for l in d.lines]
        doc = L.get("doc", "")
        hdr = tool_lines + [prev_ext,
                            "## Part of %s.gd, split by layer (tools/split_gd.py; docs/architecture/README.md)." % stem,
                            "## Layer %d of %d: %s" % (i + 1, len(layers), doc),
                            "## Holds no behaviour of its own beyond what was moved here verbatim; the finished",
                            "## object is %s.gd, which extends the top layer." % stem, ""]
        files[os.path.join(base_dir, fname)] = hdr + body
        prev_ext = 'extends "%s/%s"' % (res_dir, fname)
    leaf_body = [l for d in decls if out[d.name] == len(layers) for l in d.lines]
    new_header = []
    for l in header:
        new_header.append(prev_ext if l.strip().startswith("extends") else l)
    while new_header and new_header[-1].strip() == "":
        new_header.pop()
    new_header += ["##", "## SPLIT BY LAYER (tools/split_gd.py, plan tools/split_plans/%s.json; docs/architecture/README.md)." % stem,
                   "## This file is the top of an inheritance chain; each layer may only use what is below it:"]
    for i in range(len(layers) - 1, -1, -1):
        new_header.append("##   %s_%s.gd  %s" % (stem, layers[i]["suffix"], layers[i].get("doc", "")))
    new_header += ["##   (engine base: %s)" % ext_line.strip().split(None, 1)[1], ""]
    files[os.path.abspath(path)] = new_header + leaf_body + tail
    for fp in files:
        if fp != os.path.abspath(path) and os.path.exists(fp):
            raise SystemExit("refusing to overwrite existing %s" % fp)
    for fp, lines in files.items():
        data = "\n".join(lines) + ("\n" if trailing_nl or fp != os.path.abspath(path) else "")
        fd, tmp = tempfile.mkstemp(dir=base_dir, suffix=".tmp")
        with os.fdopen(fd, "w", encoding="utf-8", newline="\n") as f:
            f.write(data)
        os.replace(tmp, fp)
        print("wrote %s (%d lines)" % (fp, len(lines)))
    return 0


if __name__ == "__main__":
    if len(sys.argv) < 3:
        print(__doc__)
        sys.exit(2)
    cmd = sys.argv[1]
    if cmd == "inspect":
        inspect(sys.argv[2])
    elif cmd in ("plan", "apply"):
        sys.exit(run(sys.argv[2], sys.argv[3], cmd == "apply"))
    else:
        print(__doc__)
        sys.exit(2)
